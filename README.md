# Code Aster Bridge

Code Aster Bridge (nom susceptible de changer) est une version de
[code_aster](https://code-aster.org), le code de calcul par éléments finis d'EDF, complétée pour
les ouvrages d'art. Une étude s'écrit et se lance depuis Visual Studio Code, où s'affichent aussi
les résultats.

```python
LIGNES = CALC_LIGNE_INFL(                                  # lignes d'influence exactes
    MATR_RIGI=RIGI, CHAM_MATER=CHMAT, CARA_ELEM=CARA, GROUP_NO="CHEMIN",
    EFFET=_F(NOM="M_B", NOM_CHAM="EFGE", GROUP_MA="E20", GROUP_NO="B", NOM_CMP="MFY"),
)
TRAFIC = CALC_TRAFIC(                                      # position la plus défavorable du LM71
    LIGNE_INFL=_F(TABLE=LIGNES, NOM_PARA="M_B"), CHARGE=_F(NOM="LM71", MODELE="LM71")
)
```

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

**Windows 11** : le [dossier public][drive] contient le logiciel, l'extension VS Code, quatre
exemples commentés et un mode d'emploi (`LISEZMOI.txt`). Aucun droit d'administrateur n'est
nécessaire.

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
| [`construction_windows_sans_admin.md`](asterbridge/doc/construction_windows_sans_admin.md) | Construire la version Windows |
| [`editeurs/vs-code-aster`](editeurs/vs-code-aster) | Extension VS Code |
| [`licences.md`](asterbridge/doc/licences.md) | Outils, dépendances et licences |

## Avertissement

Le logiciel est en cours de vérification. Ses résultats sont comparés à des solutions analytiques et
à des calculs publiés, mais il contient certainement des erreurs. Ils restent sous la responsabilité
de la personne qui mène le calcul. Pour signaler un problème, ouvrir un ticket dans ce dépôt.

Licence GPL-3.0, comme code_aster (EDF) et l'extension VS Code Aster (Simvia), dont ce projet est
indépendant. Ajouts : copyright 2026 Anas Hafid.

[drive]: https://drive.google.com/drive/folders/16NyfKwp5-28Xpq--jevteB6h32TEM5hQ
