# Code Aster Bridge

Code Aster Bridge (nom susceptible de changer), c'est [code_aster](https://code-aster.org) avec des
commandes en plus pour calculer des ponts. On écrit et on lance les calculs depuis VS Code, et on y
regarde les résultats.

```python
LIGNES = CALC_LIGNE_INFL(                                  # lignes d'influence exactes
    MATR_RIGI=RIGI, CHAM_MATER=CHMAT, CARA_ELEM=CARA, GROUP_NO="CHEMIN",
    EFFET=_F(NOM="M_B", NOM_CHAM="EFGE", GROUP_MA="E20", GROUP_NO="B", NOM_CMP="MFY"),
)
TRAFIC = CALC_TRAFIC(                                      # position la plus défavorable du LM71
    LIGNE_INFL=_F(TABLE=LIGNES, NOM_PARA="M_B"), CHARGE=_F(NOM="LM71", MODELE="LM71")
)
```

(extrait simplifié de l'exemple 2, fourni avec la version Windows)

## Ce qui est ajouté à code_aster

- **Trafic** : lignes et surfaces d'influence, charges de l'EN 1991-2 et du Fascicule 61, convois
  quelconques.
- **Combinaisons** : EN 1990, enveloppes avec valeurs concomitantes, calculs non linéaires.
- **Barres** : charges en travée, efforts exacts entre les nœuds, torsion gênée, poutres courbes.
- **Câbles** : caténaire élastique, recherche de forme, réglage, modes propres sous tension.
- **Vent** : EN 1991-1-4, rafales, flottement, détachement tourbillonnaire.
- **Béton et précontrainte** : fluage, retrait, relaxation, pertes, phases de construction.
- **Visual Studio Code** : aide à la saisie, lancement des calculs, visualisation des résultats.

## Installation

**Windows 11** : tout est dans [ce dossier][drive] (logiciel, extension VS Code, quatre exemples).
Commencez par `LISEZMOI.txt`.

**Linux**, depuis les sources, avec [pixi](https://pixi.sh) :

```sh
git clone https://github.com/Pavlishenku/Code-Aster-Bridge.git && cd Code-Aster-Bridge
pixi install
pixi run bash -c 'export ASTER_CONFIG=$PWD/env.d/asterbridge_pixi.sh; \
  ./waf_mpi configure --without-repo --prefix=$PWD/../install && ./waf_mpi install -j 4'
pixi run ../install/bin/run_aster etude.export
```

## Documentation

| Document | Contenu |
|---|---|
| [`asterbridge/doc/`](asterbridge/doc) | Une fiche par module : commandes, méthodes, limites |
| [`construction_windows.md`](asterbridge/doc/construction_windows.md) | Construire la version Windows |
| [`editeurs/vs-code-aster`](editeurs/vs-code-aster) | Extension VS Code |
| [`licences.md`](asterbridge/doc/licences.md) | Outils, dépendances et licences |

## Avertissement

Il reste sûrement des erreurs. Vérifiez vos résultats, vous en restez responsable. Le code de calcul
est fourni tel quel, sans aucune garantie.

Ce projet part de la version officielle de code_aster (EDF) et de l'extension VS Code Aster (Simvia),
que j'ai modifiées. Ni EDF ni Simvia n'ont vérifié ou approuvé cette version, qui n'a rien à voir
avec eux. En cas de problème, ouvrez un ticket ici plutôt que de les contacter.

Licence GPL-3.0, comme les deux projets d'origine. Ajouts : copyright 2026 Anas Hafid.

[drive]: https://drive.google.com/drive/folders/16NyfKwp5-28Xpq--jevteB6h32TEM5hQ
