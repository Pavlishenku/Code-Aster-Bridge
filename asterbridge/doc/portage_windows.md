# Portage Windows

## Constat

Un code_aster natif Windows existe déjà : le paquet conda-forge `code-aster`
est publié pour `win-64` depuis la version 18.1.7 (18.1.17 à ce jour), en
version séquentielle (`nompi`). Sa recette (dépôt
`conda-forge/code-aster-feedstock`, répertoire `recipe/`) passe 2289 des 2289
cas-tests de la liste `submit` ; 62 cas sont exclus
(`known_failures_windows.list`), principalement ceux qui demandent PETSc,
MISS3D ou le parallélisme.

La chaîne retenue par conda-forge :

| Élément | Choix |
|---|---|
| Fortran | Intel ifx 2026.1 (`/integer-size:64 /real-size:64 /names:lowercase /assume:underscore /fpscomp:logicals /recursive /heap-arrays:0 ...`) |
| C et C++ | clang-cl, ABI MSVC (`/MD`, C++20) |
| BLAS, LAPACK | Intel MKL |
| Solveur direct | `mumps-seq` compilé ifx (variante `ifx_*`) |
| MED, HDF5, MFront | paquets conda-forge `win-64` (libmed 4.2, mfront 5.1) |
| Construction | `waf` avec `--check-fortran-compiler=ifort --msvc-entry --disable-mpi --disable-petsc --enable-openmp` |
| Adaptations | correctif `windows_msvc_ifx.patch` (≈ 8000 lignes, 119 fichiers) : exports `.def`, modules Python mandataires qui chargent `aster.dll`, remplacement des appels POSIX de `bibc` (signaux, `mmap`, `/proc`), lanceurs `.bat` |

Le code amont contient aussi une voie MinGW en compilation croisée
(`--mingw-cross-compilation`), utilisée par la distribution « Code_Aster for
Windows » de SimulEase. Les deux voies ne se mélangent pas : une bibliothèque
MinGW (gfortran, libstdc++) n'est pas liable à une bibliothèque MSVC.

## Ce que cela implique pour AsterBridge

- **Aucun conflit avec nos ajouts.** Les 119 fichiers du correctif Windows et
  les fichiers modifiés par AsterBridge depuis la base amont sont disjoints.
  Appliqué à notre arbre, le correctif ne bute que sur 4 fichiers, par dérive
  amont depuis la 18.1.17 (`time_stepper.py`, `toolbox.py`, `run_aster.bat`,
  `run_ctest.bat`).
- **Notre Fortran doit compiler sous gfortran et sous ifx.** Il suit déjà les
  conventions de code_aster (`integer(kind=8)`, `real(kind=8)`, pas d'appel
  système) ; les nouveaux opérateurs et éléments passent par `ex0000.F90` et
  les catalogues, que le correctif ne touche pas.
- **Une seule machine : OpenMP suffit.** AsterBridge s'utilise sur une
  machine à la fois. La construction Windows calcule déjà sur plusieurs cœurs
  (OpenMP, MKL et MUMPS multi-fils) ; MPI, qui sert surtout à répartir un
  calcul entre plusieurs machines, n'est pas visé. La parallélisation des
  calculs indépendants de nos macro-commandes est un sujet de discussion
  future.
- **Sans PETSc.** Nos commandes n'utilisent que
  MUMPS et les solveurs internes : elles sont concernées par la limite de
  taille de `mumps-seq` sans renumérotation METIS/SCOTCH (manque de mémoire
  vers 800 000 degrés de liberté), sans effet sur les modèles de ponts en
  barres et en plaques.
- **L'extension VS Code est déjà multiplateforme** ; il lui suffira de
  connaître le chemin du lanceur Windows (`run_aster.bat`).

## Réalisation

Les fichiers du portage sont sous `asterbridge/windows/` :

| Fichier | Rôle |
|---|---|
| `pixi.toml` | environnements `win-64` séquentiels, résolus ensemble (mêmes versions) : `build` (ifx, clang-cl, Visual Studio Build Tools 2022, fichiers de développement) et `runtime` (ce qu'il faut pour calculer : Python 3.14, numpy 2.5, MKL, `mumps-seq` ifx, HDF5 2.2, libmed 4.2, medcoupling 9.16, MFront 5.1, mêmes versions que le paquet conda-forge 18.1.17) ; l'environnement Linux reste dans `pixi.toml` à la racine |
| `patches/` | dans l'ordre d'application, les quatre correctifs de la recette : `make_shared_use_env_FC_fallback`, `numpy_py313_compat` (numpy 2), `windows_msvc_ifx` recalé sur notre arbre, `windows_catalo_no_sh` ; puis les nôtres : `msvc_portable_detection` (`waf` accepte une copie portable de MSVC, inconnue du registre et de `vswhere`) et `run_aster_spaces` (chemins avec espaces) |
| `build.bat` | construction et installation dans l'environnement, d'après `recipe/build.bat` ; modes `tests` et `package` |
| `config/` | lancement des cas-tests (`run_win_testcases.py`, avec une option `ASTER_TESTS_REGEX` ajoutée), listes d'exclusion de conda-forge, `update_version.py`, assemblage de la distribution (`package.py`) |
| `msvc_portable.bat` | copie portable de MSVC à la place de Visual Studio, sans droits d'administrateur ([guide](construction_windows_sans_admin.md)) |
| `LICENSE-conda-forge.txt` | licence BSD-3 des scripts et correctifs repris de la recette (révision `01c13461` du 29/11/2026) |

**Recalage du correctif.** Sur les 4 fichiers en dérive, deux ne demandaient
rien : `toolbox.py` s'applique dès que `make_shared_use_env_FC_fallback` est
appliqué avant, comme dans la recette, et la correction de `time_stepper.py` est
déjà dans le code amont. Les deux lanceurs `.bat` sont en fins de ligne CRLF
dans l'arbre et LF dans le correctif : le correctif recalé porte des CRLF.

**MGIS 3.1.** L'environnement reste sur MGIS 3.1 et MFront 5.1 : les en-têtes de
MGIS 3.2 (`MGIS_EXPORT [[nodiscard]]`) sont refusés par clang-cl.

**Arbre de construction séparé.** `build.bat` applique les correctifs dans un
second arbre de travail Git (`..\asterbridge-win` par défaut, variable
`ASTERBRIDGE_WIN_SRC`), remis à `HEAD` à chaque construction : l'arbre de
développement et la fusion avec `upstream/main` ne sont pas touchés. code_aster
est installé dans l'environnement (`%CONDA_PREFIX%\Library`), comme le paquet
conda-forge.

## Construire sous Windows

Prérequis : Windows 10 ou 11 64 bits, Git, pixi, Visual Studio Build Tools
(charge de travail « Développement Desktop en C++ », kit Windows) pour
l'éditeur de liens MSVC, que l'environnement trouve par `vswhere`. Sans droits
d'administrateur : [`construction_windows_sans_admin.md`](construction_windows_sans_admin.md).

```bat
cd AsterBridge
pixi run --manifest-path asterbridge\windows\pixi.toml -e build build
pixi run --manifest-path asterbridge\windows\pixi.toml -e build test
pixi run --manifest-path asterbridge\windows\pixi.toml -e build package
```

Le mode `test` lance la liste
`submit` de code_aster, moins les exclusions de la recette (PETSc, MISS3D,
parallélisme). Un calcul se lance ensuite par
`pixi run --manifest-path asterbridge\windows\pixi.toml run_aster etude.export`.

## Distribution

`package` produit deux livrables équivalents, sans droits d'administrateur :

- **archive** `AsterBridge-<version>-win64.zip`, à décompresser n'importe où ;
- **MSI** `AsterBridge-<version>-win64.msi` installé pour l'utilisateur seul
  (`%LOCALAPPDATA%\Programs\AsterBridge`), qui ajoute le dossier au `PATH` de
  l'utilisateur, inscrit `HKCU\Software\AsterBridge\InstallDir` (pour l'extension
  VS Code) et crée une entrée « AsterBridge » du menu Démarrer (console prête à
  l'emploi) ; désinstallation par « Applications » de Windows. Le MSI est
  construit par WiX 5 (`dotnet tool install --global wix`).

Contenu : l'environnement `runtime` (sans compilateurs ni Visual Studio : les
DLL Visual C++ font partie de l'environnement) et les fichiers installés par
`waf`, repérés par différence avec l'environnement avant la première
installation. À la racine, `run_aster.bat` et `run_ctest.bat` fixent
`CONDA_PREFIX` sur le dossier de la distribution et complètent le `PATH`, comme
`conda activate`, d'où code_aster déduit ses chemins. `package.py` signale les
fichiers installés qui contiennent encore le chemin de construction.

## Vérifié sous Wine

Construction complète le 30 décembre 2026 sous Linux avec Wine 12.0-rc3, les
outils Windows eux-mêmes (ifx 2026.3, clang-cl 21.1, éditeur de liens MSVC
14.44, kit Windows 10.0.26100) et le `build.bat` du dépôt, l'arbre des sources
corrigées étant préparé à part :

- **Construction** : configuration, compilation (10 161 tâches), édition de
  liens des DLL, catalogues et installation réussies, en une heure environ
  sur 4 cœurs.
- **Cas-tests AsterBridge** : les 93 cas des modules ajoutés (non publiés) sont
  justes, avec les mêmes alarmes que sous Linux.
  La liste `submit` de code_aster est en cours.
- **Archive** : 26 942 fichiers, textes de licence compris, 606 Mo ; décompressée dans un dossier dont le
  nom contient un espace, elle calcule sans l'environnement de construction
  (matériaux, lois MFront fournies, études à plusieurs fichiers de commandes).
- **Voie sans administrateur** : `portable-msvc.py`, `msvc_portable.bat` et
  l'activation de `vs2022_win-64` donnent une chaîne qui compile et lie.

Défauts révélés et corrigés : détection par `waf` d'une copie portable de MSVC,
MGIS 3.2 incompatible avec clang-cl, commande Python de `build.bat`, dossier des
données figé dans l'archive, chemins avec espaces dans `run_aster`.

Limite de l'archive : une loi MFront écrite par l'utilisateur
(`CREA_LIB_MFRONT`) demande un compilateur C++, que l'archive ne contient pas.

Wine reproduit l'interface de Windows sans être Windows : ces résultats ne
dispensent pas d'un essai sur une machine réelle.

## Reste à faire sur une machine Windows

1. Construire par `build.bat` et passer `build.bat tests`.
2. Construire et installer le MSI (WiX n'a pas été essayé sous Wine).
3. Vérifier que l'extension VS Code pilote `run_aster.bat` de la distribution.
   Sous Linux, « Locate code_aster install » règle bien ses chemins sur le
   dossier de l'archive ; le lancement d'un calcul sous Windows n'a pas été essayé.

## Voies écartées

- **MinGW (voie amont croisée)** : gfortran est le compilateur du
  développement Linux, mais la voie n'a pas de distribution maintenue par
  conda-forge ; MUMPS, MED et MFront sont à recompiler soi-même.
- **WSL2 ou Docker** : utiles pour un premier usage (l'extension VS Code sait
  piloter un solveur sous WSL), mais ce n'est pas un code natif Windows.
- **MPI** : inutile pour un usage sur une seule machine. Pour mémoire, Intel
  MPI fonctionne en prototype (issue conda-forge #190), mais PETSc, SLEPc,
  ParMETIS et ScaLAPACK ne sont pas publiés pour `win-64`.

## Sources

- Recette conda-forge : https://github.com/conda-forge/code-aster-feedstock
  (`recipe/recipe.yaml`, `recipe/build.bat`, `recipe/patches/`,
  `recipe/known_failures_windows.list`) ; PR #188 (Windows), issue #190 (MPI).
- Voie amont MinGW : `wscript` et `waftools/` de code_aster
  (`--mingw-cross-compilation`, `ASTER_PLATFORM_MINGW`).
