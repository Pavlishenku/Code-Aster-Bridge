# Construction Windows d'AsterBridge

Construction native Windows 64 bits, séquentielle, d'après la recette
conda-forge de code_aster. Procédure et contenu :
[`../doc/portage_windows.md`](../doc/portage_windows.md).

```bat
pixi run --manifest-path asterbridge\windows\pixi.toml -e build build
pixi run --manifest-path asterbridge\windows\pixi.toml -e build test
pixi run --manifest-path asterbridge\windows\pixi.toml -e build package
```

`package` produit l'archive `AsterBridge-<version>-win64.zip` et le MSI installé
pour l'utilisateur seul.

Sans Visual Studio, `msvc_portable.bat` prépare une
copie portable de MSVC :
[`../doc/construction_windows.md`](../doc/construction_windows.md).

Les correctifs, `build.bat` et les scripts de `config/` sont repris ou adaptés
de `conda-forge/code-aster-feedstock` (BSD-3-Clause, `LICENSE-conda-forge.txt`).
