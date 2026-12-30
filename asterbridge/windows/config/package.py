# --------------------------------------------------------------------
# Copyright (C) 2026 - Anas Hafid
# This file is part of a modified version of code_aster.
#
# code_aster is free software: you can redistribute it and/or modify
# it under the terms of the GNU General Public License as published by
# the Free Software Foundation, either version 3 of the License, or
# (at your option) any later version.
#
# code_aster is distributed in the hope that it will be useful,
# but WITHOUT ANY WARRANTY; without even the implied warranty of
# MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
# GNU General Public License for more details.
#
# You should have received a copy of the GNU General Public License
# along with code_aster.  If not, see <http://www.gnu.org/licenses/>.
# --------------------------------------------------------------------

"""Assemble the Windows distribution of AsterBridge.

    python package.py snapshot <build prefix> <list>
        record the files of the build environment before 'waf install'

    python package.py assemble <build prefix> <list> <runtime prefix> <dest> <version>
        copy the runtime environment and the files installed by 'waf install'
        into <dest>, add the launchers, write <dest>.zip and the WiX source
        <dest>.wxs of the per-user MSI

The distribution is a conda environment: the launchers set CONDA_PREFIX to the
folder of the distribution and extend PATH as 'conda activate' does, from which
code_aster derives its own paths (run_aster.bat, profile.bat). The build prefix
written by waf in the installed Python modules (aster_config.py: folder of the
data files) is replaced by sys.prefix. The other files that still contain it are
listed: they would not follow a move of the distribution.

The licence texts of the packages of the runtime environment are gathered in the
'licenses' folder with an index (name, version, licence, download address).
"""

import glob
import hashlib
import json
import os
import os.path as osp
import re
import shutil
import sys
import zipfile
from xml.sax.saxutils import quoteattr

ACTIVATE = r"""@echo off
:: AsterBridge {version}: environment of the distribution in this folder
set "ASTERBRIDGE_ROOT=%~dp0"
set "ASTERBRIDGE_ROOT=%ASTERBRIDGE_ROOT:~0,-1%"
set "CONDA_PREFIX=%ASTERBRIDGE_ROOT%"
set "PATH=%CONDA_PREFIX%;%CONDA_PREFIX%\Library\mingw-w64\bin;%CONDA_PREFIX%\Library\usr\bin;%CONDA_PREFIX%\Library\bin;%CONDA_PREFIX%\Scripts;%PATH%"
set PYTHONIOENCODING=UTF-8
"""

LAUNCHER = r"""@echo off
setlocal
call "%~dp0asterbridge_env.bat"
call "%CONDA_PREFIX%\Library\bin\{target}" %*
exit /b %ERRORLEVEL%
"""

CONSOLE = r"""@echo off
call "%~dp0asterbridge_env.bat"
echo Code Aster Bridge {version} : run_aster etude.export
cmd /k
"""


def listing(prefix):
    """Relative paths of the files under prefix."""
    files = set()
    for root, _, names in os.walk(prefix):
        for name in names:
            files.add(osp.relpath(osp.join(root, name), prefix).replace("\\", "/"))
    return files


def snapshot(prefix, out):
    with open(out, "w", encoding="utf-8") as f:
        f.write("\n".join(sorted(listing(prefix))))


def installed_files(prefix, before):
    with open(before, encoding="utf-8") as f:
        old = set(f.read().split("\n"))
    new = listing(prefix) - old
    # the build directory of pixi and caches are not part of the installation
    return sorted(
        p for p in new if not p.startswith(("conda-meta/", "pkgs/")) and "__pycache__" not in p
    )


def prefix_reference(path, prefix):
    """Tell whether an installed text file contains the build prefix."""
    try:
        with open(path, "rb") as f:
            data = f.read()
    except OSError:
        return False
    if b"\0" in data[:4096]:
        return False
    text = data.decode("utf-8", errors="ignore")
    return any(n in text for n in (prefix, prefix.replace("\\", "/"), prefix.replace("\\", "\\\\")))


def relocate(path, prefix):
    """Write the paths of a Python module, r"<prefix>\\..." literals, from sys.prefix."""
    with open(path, encoding="utf-8", newline="") as f:
        text = f.read()
    literal = re.compile(r"""r(["'])""" + re.escape(prefix) + r"""(\\[^"'\n]*)\1""")
    new = literal.sub(lambda m: '__import__("sys").prefix + r"' + m.group(2) + '"', text)
    with open(path, "w", encoding="utf-8", newline="") as f:
        f.write(new)


def relocate_qt(dest):
    """Write qt6.conf with relative paths: conda writes those of the build environment, and
    Qt does not start without its "platforms" plugins (frozen on a message box)."""
    for folder, up in (("", "."), (osp.join("Library", "bin"), "../..")):
        path = osp.join(dest, folder, "qt6.conf")
        if not osp.exists(path):
            continue
        with open(path, encoding="utf-8") as f:
            lines = [line.rstrip() for line in f]
        entry = re.compile(r"Prefix\s*=\s*(.*)")
        prefix = next(m.group(1) for m in map(entry.match, lines) if m)
        lines = [
            f"Prefix = {up}" if entry.match(line) else line.replace(prefix + "/", "")
            for line in lines
        ]
        with open(path, "w", encoding="utf-8", newline="\r\n") as f:
            f.write("\n".join(lines) + "\n")


def gather_licenses(runtime, source_license, dest):
    """Copy the licence texts of the conda packages of the runtime environment
    into <dest>/licenses, with those of code_aster, and write their index."""
    out = osp.join(dest, "licenses")
    os.makedirs(out, exist_ok=True)
    shutil.copy2(source_license, osp.join(out, "LICENSE_code_aster.txt"))
    index = []
    for meta in sorted(glob.glob(osp.join(runtime, "conda-meta", "*.json"))):
        with open(meta, encoding="utf-8") as f:
            pkg = json.load(f)
        texts = osp.join(pkg.get("extracted_package_dir") or "", "info", "licenses")
        if osp.isdir(texts):
            shutil.copytree(texts, osp.join(out, pkg["name"]), dirs_exist_ok=True)
        else:
            print("warning: no licence text for", pkg["name"])
        index.append("\t".join((pkg["name"], pkg["version"], pkg.get("license", ""), pkg["url"])))
    with open(osp.join(out, "INDEX.txt"), "w", encoding="utf-8", newline="\r\n") as f:
        f.write("\n".join(index) + "\n")


def component_id(rel):
    return "c" + hashlib.sha1(rel.encode("utf-8")).hexdigest()[:24]


def directory_tree(files):
    tree = {}
    for rel in files:
        node = tree
        for part in rel.split("/")[:-1]:
            node = node.setdefault(part, {})
        node.setdefault("", []).append(rel)
    return tree


def wxs_directories(node, path, out, indent):
    pad = " " * indent
    for rel in node.get("", []):
        out.append(
            f'{pad}<Component Id="{component_id(rel)}" Guid="*">'
            f'<File Id="f{component_id(rel)[1:]}" Source={quoteattr(rel.replace("/", chr(92)))} />'
            "</Component>"
        )
    for name in sorted(k for k in node if k):
        sub = f"{path}/{name}" if path else name
        out.append(f'{pad}<Directory Id="d{component_id(sub)[1:]}" Name={quoteattr(name)}>')
        wxs_directories(node[name], sub, out, indent + 2)
        out.append(f"{pad}</Directory>")


def write_wxs(dest, files, version):
    """WiX 4 source of a per-user MSI: the files go
    to %LOCALAPPDATA%\\Programs\\AsterBridge, the folder is appended to the
    user PATH, a Start menu entry opens a console of the distribution. The file
    sources are relative to <dest>, given to 'wix build' by '-bindpath'. The
    files of a per-user installation lie in the user profile, where 'wix msi
    validate' (not run by 'wix build') would report ICE38, ICE64 and ICE91: they
    expect a registry key path and a RemoveFile entry per folder."""
    body = []
    wxs_directories(directory_tree(files), "", body, 8)
    refs = "\n".join(f'      <ComponentRef Id="{component_id(rel)}" />' for rel in files)
    text = f"""<?xml version="1.0" encoding="utf-8"?>
<Wix xmlns="http://wixtoolset.org/schemas/v4/wxs">
  <Package Name="AsterBridge" Manufacturer="AsterBridge" Version="{version}"
           UpgradeCode="6f3c8a52-2b7e-4c1d-9e0a-7d41b5a8c903" Scope="perUser"
           Compressed="yes" Language="1036">
    <MajorUpgrade DowngradeErrorMessage="Une version plus récente d'AsterBridge est déjà installée." />
    <MediaTemplate EmbedCab="yes" CompressionLevel="high" MaximumUncompressedMediaSize="1024" />
    <StandardDirectory Id="LocalAppDataFolder">
      <Directory Id="ProgramsDir" Name="Programs">
      <Directory Id="INSTALLFOLDER" Name="AsterBridge">
{chr(10).join(body)}
        <Component Id="cUserPath" Guid="*">
          <Environment Id="ePath" Name="PATH" Value="[INSTALLFOLDER]" Part="last"
                       Action="set" System="no" Permanent="no" />
          <RegistryValue Root="HKCU" Key="Software\\AsterBridge" Name="InstallDir"
                         Type="string" Value="[INSTALLFOLDER]" KeyPath="yes" />
        </Component>
      </Directory>
      </Directory>
    </StandardDirectory>
    <StandardDirectory Id="ProgramMenuFolder">
      <Component Id="cShortcut" Guid="*">
        <Shortcut Id="sConsole" Name="AsterBridge" Description="Console AsterBridge"
                  Target="[INSTALLFOLDER]asterbridge_console.bat" WorkingDirectory="PersonalFolder" />
        <RegistryValue Root="HKCU" Key="Software\\AsterBridge" Name="Shortcut"
                       Type="integer" Value="1" KeyPath="yes" />
      </Component>
    </StandardDirectory>
    <Feature Id="Main" Title="AsterBridge">
{refs}
      <ComponentRef Id="cUserPath" />
      <ComponentRef Id="cShortcut" />
    </Feature>
  </Package>
</Wix>
"""
    with open(dest + ".wxs", "w", encoding="utf-8") as f:
        f.write(text)


def assemble(prefix, before, runtime, dest, version):
    files = installed_files(prefix, before)
    if not files:
        sys.exit("error: no file installed by waf was found")
    print(f"{len(files)} files installed by waf")
    if osp.exists(dest):
        shutil.rmtree(dest)
    shutil.copytree(runtime, dest, ignore=shutil.ignore_patterns("conda-meta", "__pycache__"))
    for rel in files:
        target = osp.join(dest, rel)
        os.makedirs(osp.dirname(target), exist_ok=True)
        shutil.copy2(osp.join(prefix, rel), target)
        if rel.endswith(".py"):
            relocate(target, prefix)
    for rel in files:
        if prefix_reference(osp.join(dest, rel), prefix):
            print("warning: the build prefix is written in", rel)
    relocate_qt(dest)

    root = osp.dirname(osp.dirname(osp.dirname(osp.dirname(osp.abspath(__file__)))))
    gather_licenses(runtime, osp.join(root, "LICENSE"), dest)

    with open(osp.join(dest, "asterbridge_env.bat"), "w", newline="\r\n") as f:
        f.write(ACTIVATE.format(version=version))
    for name in ("run_aster.bat", "run_ctest.bat"):
        with open(osp.join(dest, name), "w", newline="\r\n") as f:
            f.write(LAUNCHER.format(target=name))
    with open(osp.join(dest, "asterbridge_console.bat"), "w", newline="\r\n") as f:
        f.write(CONSOLE.format(version=version))

    content = sorted(listing(dest))
    with zipfile.ZipFile(dest + ".zip", "w", zipfile.ZIP_DEFLATED, allowZip64=True) as z:
        top = osp.basename(dest)
        for rel in content:
            z.write(osp.join(dest, rel), f"{top}/{rel}")
    write_wxs(dest, content, version)
    print(f"{len(content)} files in {dest}.zip and {dest}.wxs")


def main(argv):
    if len(argv) == 4 and argv[1] == "snapshot":
        snapshot(argv[2], argv[3])
    elif len(argv) == 7 and argv[1] == "assemble":
        assemble(*argv[2:])
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main(sys.argv)
