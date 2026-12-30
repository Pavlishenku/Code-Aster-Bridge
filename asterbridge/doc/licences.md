# Licences, outils et dépendances

AsterBridge est publié sous GPL-3.0, comme code_aster et l'extension VS Code
Aster. Ce document cite les composants tiers et leurs licences, relevées le
30 décembre 2026 dans les métadonnées des paquets installés (`conda-meta`) ou
dans les fichiers de licence des outils ; elles sont à relever de nouveau à
chaque changement de version. Il n'a pas valeur d'avis juridique.

## Code repris dans le dépôt

| Composant | Emplacement | Licence |
|---|---|---|
| code_aster (EDF) | racine | GPL-3.0 |
| VS Code Aster (Simvia) | `editeurs/vs-code-aster/` | GPL-3.0 |
| Recette conda-forge de code_aster | `asterbridge/windows/` (correctifs, `build.bat`, `config/`) | BSD-3-Clause ([texte](../windows/LICENSE-conda-forge.txt)) |
| beamplusplus (keta), algorithmes réécrits | `bibfor/asterbridge/` | MIT, même auteur |

Aucun fichier de Microsoft ni d'Intel n'est versé au dépôt.

## Outils de construction Windows

| Outil | Rôle | Licence |
|---|---|---|
| Intel ifx 2026.3 | Fortran | propriétaire : *Intel End User License Agreement for Developer Tools* |
| MSVC 14.44 et kit Windows 10.0.26100 | éditeur de liens, en-têtes, bibliothèques | propriétaire : licence de Visual Studio Build Tools |
| clang-cl 21.1 (LLVM) | C et C++ | Apache-2.0 avec exception LLVM |
| pixi | environnements | BSD-3-Clause |
| `portable-msvc.py` | copie portable de MSVC sous Windows | aucune licence indiquée dans le script : l'utiliser depuis sa page, ne pas le verser au dépôt |
| `msvc-wine` | téléchargement de MSVC sous Linux | ISC (scripts seuls, non les outils téléchargés) |
| Wine 12.0-rc3 (Staging) | essai de la chaîne Windows sous Linux | LGPL-2.1 |
| WiX 5 | MSI | MS-RL |
| waf 2.1.5 | construction | BSD-3-Clause |

Les outils de compilation de Microsoft et d'Intel ne se redistribuent pas.
Chaque utilisateur les télécharge chez l'éditeur et en accepte lui-même la
licence.

## Dépendances à l'exécution (Windows)

| Composant | Version | Licence |
|---|---|---|
| Python | 3.14 | Python-2.0 (PSF) |
| numpy, scipy, HDF5 | 2.5, 1.18, 2.3 | BSD-3-Clause |
| PyYAML | 6.0 | MIT |
| matplotlib | 3.11 | PSF-2.0 |
| MED (`libmed`) | 4.2 | LGPL-3.0 |
| medcoupling | 9.16 | LGPL-2.1 ou ultérieure |
| MUMPS séquentiel, Scotch | 5.8, 7.0 | CeCILL-C |
| METIS | 5.2 | Apache-2.0 |
| MFront (TFEL) | 5.1 | GPL-3.0 |
| MGIS | 3.1 | LGPL-3.0 et CeCILL-C |
| Boost | 1.90 | BSL-1.0 |
| OpenMP (LLVM), TBB | 23.1, 2023.2 | Apache-2.0 (avec exception LLVM pour OpenMP) |
| Qt 6, PySide6 (par matplotlib) | 6.12 | LGPL-3.0 |
| Intel MKL | 2026.3 | propriétaire, redistribuable sans modification : *Intel Simplified Software License* |
| Bibliothèques d'exécution Intel Fortran | 2026.3 | propriétaire : *Intel End User License Agreement for Developer Tools*, redistribution limitée aux fichiers désignés |
| Bibliothèques Visual C++ et UCRT | 14.52, 10.0.28000 | propriétaire : licences de Microsoft |

Ce tableau cite les composants principaux ; liste complète, versions et
licences (depuis Linux ou Windows) :

```sh
pixi list --manifest-path asterbridge/windows/pixi.toml --platform win-64 \
  -e runtime --fields name,version,license
```

## Diffusion de la version Windows

L'archive contient dans `licenses/` les textes de licence de ses composants et
leur liste (`INDEX.txt`) ; les sources de code_aster et des ajouts sont celles
du dépôt public.

**Point ouvert** : l'archive réunit des programmes sous GPL-3.0 (code_aster,
MFront) et des bibliothèques propriétaires (MKL, bibliothèques d'exécution
Intel). La GPL-3.0 ne l'admet sans réserve que pour des « bibliothèques
système » (article 1), ce qui n'est pas établi pour MKL. Une construction avec
OpenBLAS n'en réglerait qu'une partie, les bibliothèques d'exécution d'ifx
restant nécessaires.

## Sources

- Licence de Visual Studio Build Tools :
  https://visualstudio.microsoft.com/license-terms/ et
  https://devblogs.microsoft.com/cppblog/updates-to-visual-studio-build-tools-license-for-c-and-cpp-open-source-projects/
- WiX : https://docs.firegiant.com/wix/
- `msvc-wine` : https://github.com/mstorsjo/msvc-wine
- GPL-3.0 : fichier `LICENSE` à la racine.
