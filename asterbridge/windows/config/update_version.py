# Write code_aster/pkginfo.py for a build without repository information
# (waf --without-repo), adapted from config/update_version.py of the conda-forge
# code_aster recipe (BSD-3-Clause, see ../LICENSE-conda-forge.txt): the version
# comes from PKG_VERSION, the commit from git when available.
import os
import subprocess
from time import strftime


def main():
    version = os.environ["PKG_VERSION"]
    version_tuple = tuple(int(x) for x in version.split("."))
    try:
        chash = subprocess.run(
            ["git", "rev-parse", "--short=10", "HEAD"], capture_output=True, text=True, check=True
        ).stdout.strip()
    except (OSError, subprocess.CalledProcessError):
        chash = "n/a"
    with open("./code_aster/pkginfo.py", "w") as f:
        curr_time = strftime("%d/%m/%Y")
        f.write(
            f'pkginfo = ({version_tuple}, "{chash}", "asterbridge", "{curr_time}", "n/a", 1,'
            ' ["no source repository"],)\n'
        )


if __name__ == "__main__":
    main()
