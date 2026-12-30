# Construire AsterBridge sous Windows 11 sans droits d'administrateur

Tout s'installe dans des dossiers de l'utilisateur, sans élévation. La
procédure reprend la chaîne décrite dans
[`portage_windows.md`](portage_windows.md) ; seul Visual Studio Build Tools,
dont l'installation demande par défaut un administrateur, est remplacé par une copie portable.

> **État : essayée sous Wine, pas encore sur une machine Windows.** L'étape 3,
> l'activation, la construction et l'archive y ont fonctionné le 30 décembre
> 2026 ([détail](portage_windows.md#vérifié-sous-wine)) ; les étapes 1, 2, le
> `git worktree` de l'étape 5 et le MSI n'ont pas été essayés.

## Prérequis

- Windows 11 64 bits, un dossier où l'utilisateur peut écrire, à chemin court
  et sans espace : `C:\ab` ci-dessous (à défaut `%USERPROFILE%\ab`). Le chemin
  court évite la limite de 260 caractères sans modifier le registre.
- Espace disque : environ 10 Go (estimation à partir des dossiers mesurés sous
  Wine), 20 Go par prudence.
- Accès à `github.com`, `conda.anaconda.org` et aux serveurs de Microsoft.
- Aucune règle d'entreprise (AppLocker, WDAC) n'interdisant les exécutables
  hors de `Program Files` : cette interdiction ne se contourne pas, il faut
  alors s'adresser au service informatique.

Toutes les commandes se tapent dans une **invite de commandes** (`cmd`)
ordinaire.

## 1. pixi

```bat
mkdir C:\ab\bin
cd /d C:\ab
curl -L -o pixi.zip https://github.com/prefix-dev/pixi/releases/latest/download/pixi-x86_64-pc-windows-msvc.zip
tar -xf pixi.zip -C bin
set "PATH=C:\ab\bin;%PATH%"
set "PIXI_HOME=C:\ab\pixi"
pixi --version
```

pixi est un exécutable unique. Les deux `set` ne valent que pour la console en
cours : les répéter à chaque ouverture.

## 2. Git, Python et .NET

```bat
pixi global install git python dotnet-sdk
set "PATH=C:\ab\pixi\bin;%PATH%"
git --version
python --version
```

.NET ne sert qu'à construire le MSI (étape 6).

## 3. MSVC et kit Windows portables

`portable-msvc.py` (script tiers ; conditions d'usage à lire
sur sa page) télécharge les paquets depuis les serveurs de Microsoft et les
décompresse, sans rien installer :

```bat
curl -L -o portable-msvc.py https://gist.githubusercontent.com/mmozeiko/7f3162ec2988e81e56d5c4e22cde9977/raw/portable-msvc.py
python portable-msvc.py --vs 2022 --show-versions
python portable-msvc.py --vs 2022 --msvc-version 14.44
```

- Lire le script avant de l'exécuter.
- Il demande d'accepter la licence de Visual Studio : ce choix, et la
  vérification que l'usage y est conforme, reviennent à l'utilisateur. Les
  fichiers obtenus ne se redistribuent pas.
- Prendre la version 14.44, celle du paquet `vs2022_win-64` ; si elle n'est
  plus proposée, la plus récente des versions 14.4x affichées.

Résultat : `C:\ab\msvc`, avec `setup_x64.bat`.

## 4. Sources

```bat
git clone https://github.com/Pavlishenku/Code-Aster-Bridge.git C:\ab\src
cd /d C:\ab\src
```


## 5. Construction et cas-tests

```bat
set "ASTERBRIDGE_WIN_SRC=C:\ab\w"
call asterbridge\windows\msvc_portable.bat C:\ab\msvc
pixi run --manifest-path asterbridge\windows\pixi.toml -e build where cl link ifx clang-cl
pixi run --manifest-path asterbridge\windows\pixi.toml -e build build
pixi run --manifest-path asterbridge\windows\pixi.toml -e build test
```

`msvc_portable.bat` présente la copie portable à l'endroit où l'activation de
`vs2022_win-64` cherche Visual Studio ; il n'agit que sur la console en cours.
Dans la sortie de `where`, le premier `link.exe` doit être celui de
`C:\ab\msvc`, et non celui de Git.

L'activation peut afficher « Didn't find any windows 10 SDK » : elle lit le
registre, où la copie portable n'est pas inscrite. Le message est sans effet si
`where` trouve les quatre programmes.

## 6. Archive et MSI

```bat
dotnet tool install --tool-path C:\ab\bin wix --version 5.0.2
pixi run --manifest-path asterbridge\windows\pixi.toml -e build package
```

Livrables dans `C:\ab\w\dist` : l'archive `.zip`, à décompresser n'importe où,
et le MSI installé pour l'utilisateur seul. Sans WiX, seule l'archive est
produite.

## En cas d'échec

| Symptôme | Cause probable et remède |
|---|---|
| `cl` ou `link` introuvable | `msvc_portable.bat` non appelé dans cette console, ou appelé sans `call` |
| `link: extra operand` | le `link` de Git passe avant celui de MSVC : lancer depuis `cmd`, non depuis Git Bash |
| `LNK1104` sur `kernel32.lib` ou `ucrt.lib` | kit Windows absent de `LIB` : reprendre l'étape 3 |
| `configure` échoue | lire `C:\ab\w\build\config.log` |
| Mémoire insuffisante sur les fichiers `bibcxx` | `set CPU_COUNT=4` avant `build` |
| Chemin trop long | raccourcir `C:\ab` et `ASTERBRIDGE_WIN_SRC` |

## Désinstallation

Supprimer `C:\ab` ; le MSI se retire par « Applications » de Windows.

## Sources

- pixi : https://pixi.prefix.dev/latest/installation/
- `portable-msvc.py` : https://gist.github.com/mmozeiko/7f3162ec2988e81e56d5c4e22cde9977
- Droits demandés par Visual Studio :
  https://learn.microsoft.com/visualstudio/install/set-defaults-for-enterprise-deployments
- Activation : paquets conda-forge `vs2022_win-64` 19.44.35207 et `ifx_win-64`
  2026.3.0.
