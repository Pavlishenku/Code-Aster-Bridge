# Code Aster Bridge

code_aster in Visual Studio Code, with the bridge engineering commands of
[Code Aster Bridge](https://github.com/Pavlishenku/Code-Aster-Bridge).

This is a modified version of [VS Code Aster](https://github.com/simvia-tech/vs-code-aster), the extension made by Simvia. It has its own identifier, commands and settings, so it does not replace the original. Simvia has no part in this version: please report problems [here](https://github.com/Pavlishenku/Code-Aster-Bridge/issues), not to them.

## What it does

- completion, documentation and diagnostics in `.comm` files, from the catalog of your code_aster;
- form editor for `.export` files, and runs from the editor;
- 3D viewer for `.med` meshes;
- results viewer for `.rmed` files: deformed shape, modes, N/V/M diagrams of beams, isovalues on plates, reactions, envelopes, influence lines, combinations, image and report export.

## Getting started

1. Install the `.vsix` file: Extensions view, `...` menu, _Install from VSIX_.
2. Press F1, run _Locate code_aster install_ and choose the folder of code_aster.
3. Open a folder with an `.export` file, then click the rocket at the top right.

If the original extension is installed too, disable one of the two: both open the same files.

License: GPL-3.0.
