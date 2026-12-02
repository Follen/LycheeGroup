#!/usr/bin/env python3
"""Build an independent WoW Forever ZIP from the pinned Retail sources."""

import argparse
import io
import subprocess
import sys
import tempfile
from pathlib import Path
from xml.etree import ElementTree
from zipfile import ZIP_DEFLATED, ZipFile, ZipInfo


ROOT = Path(__file__).resolve().parents[1]
BASE = "13bdfc74c470c3881ad84ccbd8454a98b945eae9"
VERSION = "1.3.2-forever.14"
MODULES = ("LycheeGroup", "LycheeGroup_Group", "LycheeGroup_Guide", "LycheeGroup_Notes", "LycheeGroup_UI")
PATCH = ROOT / "tools" / "forever" / "port.patch"
RETAIL_ONLY = (
    "LycheeGroup/PartyRoleCheck.lua",
    "LycheeGroup_Group/Alerts.lua",
    "LycheeGroup_Group/Applicants.lua",
    "LycheeGroup_Group/Applications.lua",
    "LycheeGroup_Group/History.lua",
    "LycheeGroup_Group/SeasonScores.lua",
    "LycheeGroup_Guide/Adapter.lua",
    "LycheeGroup_Guide/Bindings.lua",
    "LycheeGroup_Guide/Data.lua",
    "LycheeGroup_Guide/Interactions.lua",
    "LycheeGroup_Guide/Provider.lua",
    "LycheeGroup_UI/Application.lua",
    "LycheeGroup_UI/Preview.lua",
)


def git(*arguments, cwd=ROOT, check=True, input=None):
    return subprocess.run(
        ["git", *arguments], cwd=cwd, check=check, input=input, stdout=subprocess.PIPE, stderr=subprocess.PIPE
    )


def check_base():
    comparison = git("diff", "--no-ext-diff", "--quiet", BASE, "--", "addon", check=False)
    if comparison.returncode == 1:
        raise ValueError(f"addon/ has diverged from {BASE}. Rebase and review the Forever patch before building.")
    comparison.check_returncode()
    if git("ls-files", "--others", "--exclude-standard", "--", "addon").stdout:
        raise ValueError("addon/ contains untracked files. Use a clean checkout of the pinned Retail sources.")


def verify_load_files(addon):
    checked = set()

    def visit(file):
        file = file.resolve()
        if not file.is_relative_to(addon) or not file.is_file():
            raise ValueError(f"Missing or out-of-package load file {file}")
        if file in checked:
            return
        checked.add(file)
        if file.suffix == ".xml":
            for entry in ElementTree.parse(file).iter():
                target = entry.get("file")
                if target:
                    visit(file.parent / target.replace("\\", "/"))

    for name in MODULES:
        module = addon / name
        manifest = module / f"{name}.toc"
        lines = manifest.read_text(encoding="utf-8-sig").splitlines()
        for declaration in ("## Interface: 16001", "## AllowLoadGameType: camelot", f"## Version: {VERSION}"):
            if declaration not in lines:
                raise ValueError(f"{manifest.name} is missing {declaration}")
        for line in lines:
            entry = line.partition("#")[0].strip()
            if entry:
                visit(module / entry.replace("\\", "/"))
        bindings = module / "Bindings.xml"
        if bindings.is_file():
            visit(bindings)


def build(output):
    check_base()
    archive = git("-c", "core.autocrlf=false", "archive", "--format=zip", "-0", BASE, "--", *(f"addon/{name}" for name in MODULES)).stdout
    with tempfile.TemporaryDirectory(prefix="lychee-forever-") as temporary:
        staging = Path(temporary).resolve()
        with ZipFile(io.BytesIO(archive)) as source:
            source.extractall(staging)
            patch = PATCH.read_bytes().replace(b"\r\n", b"\n")
            git("apply", "--check", "--whitespace=error", "-", cwd=staging, input=patch)
            git("apply", "--whitespace=error", "-", cwd=staging, input=patch)
            addon = staging / "addon"
            for name in RETAIL_ONLY:
                (addon / name).unlink()
            verify_load_files(addon)
            library = "addon/LycheeGroup/Libs/LycheeUI/"
            frozen = {member for member in source.namelist() if member.startswith(library) and not member.endswith("/")}
            copied = {path.relative_to(staging).as_posix() for path in (staging / library).rglob("*") if path.is_file()}
            if copied != frozen or any((staging / member).read_bytes() != source.read(member) for member in frozen):
                raise ValueError("Frozen LycheeUI files differ from the pinned Retail sources.")

        output.parent.mkdir(parents=True, exist_ok=True)
        with tempfile.NamedTemporaryFile(dir=output.parent, suffix=".zip", delete=False) as pending:
            pending_path = Path(pending.name)
        try:
            with ZipFile(pending_path, "w", compression=ZIP_DEFLATED) as package:
                files = {
                    path.relative_to(addon).as_posix(): path
                    for path in addon.rglob("*")
                    if path.is_file() and path.suffix.lower() != ".md"
                }
                for name, path in sorted(files.items()):
                    member = ZipInfo(name)
                    member.create_system = 3
                    member.external_attr = 0o100644 << 16
                    member.compress_type = ZIP_DEFLATED
                    package.writestr(member, path.read_bytes(), compresslevel=9)
            pending_path.replace(output)
        finally:
            pending_path.unlink(missing_ok=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, default=ROOT / "dist" / f"LycheeGroup-Forever-{VERSION}.zip")
    output = parser.parse_args().output.resolve()
    if output.suffix.lower() != ".zip" or output.is_relative_to(ROOT / "addon"):
        parser.error("--output must be a ZIP path outside the Retail addon/ tree")
    try:
        build(output)
    except subprocess.CalledProcessError as error:
        print(error.stderr.decode(errors="replace").strip() or error, file=sys.stderr)
        return 1
    except (OSError, ValueError, ElementTree.ParseError) as error:
        print(error, file=sys.stderr)
        return 1
    print(output)
    return 0


if __name__ == "__main__":
    sys.exit(main())
