# Code Aster Bridge (nom susceptible de changer, *name subject to change*)

Code Aster Bridge (nom susceptible de changer, *name subject to change*) est une
version modifiée de code_aster 18.1, le code de calcul par éléments finis d'EDF,
complétée pour le calcul des ouvrages d'art. Elle s'accompagne d'une version
modifiée de l'extension VS Code Aster de Simvia. Le développement est en cours
et la syntaxe des commandes peut encore évoluer.

## Ajouts

Les lignes et surfaces d'influence sont calculées par `CALC_LIGNE_INFL` et
`CALC_SURF_INFL`. Elles servent au placement automatique des charges de trafic
routier et ferroviaire par `CALC_TRAFIC`, selon l'EN 1991-2, le Fascicule 61 ou
des véhicules définis par l'utilisateur ; `AFFE_CHAR_TRAFIC` transforme ensuite
le cas le plus défavorable en chargement. `CALC_TRAFIC_NL` reprend ce placement
sur la rigidité tangente d'un état non linéaire.

Les combinaisons de l'EN 1990 sont formées par `CALC_COMB_EUROCODE` et
exploitées par `CALC_ENVELOPPE`. `CALC_COMB_NL` recalcule chaque combinaison en
non linéaire, au besoin à partir de l'état final d'un phasage.

Pour les structures à barres, `CALC_CHAR_BARRE` et `AFFE_CHAR_BARRE` traitent
les charges en travée, `POST_BARRE` donne les efforts et les déplacements exacts
entre les nœuds, `CALC_LIAISON_BARRE` et `AFFE_CHAR_LIAISON_BARRE` les
relâchements et les excentricités. Deux éléments de poutre ont été ajoutés :
`POU_D_TGV`, exact en torsion gênée, et `POU_COURBE`, poutre courbe formulée en
flexibilité.

Les câbles disposent d'un élément caténaire élastique exact, `CABLE_CATENAIRE`.
La recherche de forme des ponts suspendus et le réglage des câbles relèvent de
`CALC_FORME_CABLE`, `CALC_REGLAGE` et `CALC_REGLAGE_CABLE`, l'analyse modale
autour de l'état tendu de `CALC_MODES_CABLE`. S'y ajoutent `POST_CABLE`, le
module d'Ernst des haubans (`CALC_MODULE_ERNST`, `AFFE_MATERIAU_ERNST`) et la
contre-flèche de fabrication (`CALC_CONTRE_FLECHE`). `CALC_MATR_TANG` et
`CALC_EFFORT_TANG` assemblent la rigidité tangente d'un état d'équilibre.

Le vent est traité selon l'EN 1991-1-4 : efforts statiques par `CALC_VENT`,
réponse aux rafales sur base modale par `CALC_RAFALE`, flottement par
`CALC_FLOTTEMENT` et détachement tourbillonnaire par `CALC_TOURBILLON`.

Les lois de fluage, de retrait et de relaxation de l'EC2, du BPEL, du fib 2010,
du MC90 et du modèle B3 sont fournies par `CALC_LOI_DIFFEREE` et
`CALC_CHAINE_KELVIN`, avec deux nouvelles lois de comportement : `BETON_FLUA_VIEIL`
pour les poutres multifibres et `RELAX_EC2` pour les armatures de précontrainte.
La précontrainte se calcule par `CALC_PRECONT_BARRE`, `CALC_PERTES_PRECONT` et
`CALC_PRETENSION` ; `DEFI_MAILLAGE_CABLE` maille un câble à partir de son tracé
et `DEFI_CABLE_BP` accepte désormais un béton modélisé en poutres. Les phases de
construction s'enchaînent par `CALC_PHASAGE`.

L'extension VS Code affiche directement les résultats des structures à barres et
à plaques, sans passer par ParaVis.

## Installation sous Linux

La construction s'appuie sur pixi, qui fournit tous les prérequis depuis
conda-forge.

```sh
git clone https://github.com/Pavlishenku/Code-Aster-Bridge.git
cd Code-Aster-Bridge
pixi install
pixi run bash -c 'export ASTER_CONFIG=$PWD/env.d/asterbridge_pixi.sh; \
  ./waf_mpi configure --prefix=$PWD/../install && ./waf_mpi install -j 4'
```

Un calcul se lance ensuite par `pixi run ../install/bin/run_aster etude.export`.

## Installation sous Windows

La version Windows se construit depuis les sources et reste en cours de mise au
point. Elle demande Windows 10 ou 11 en 64 bits, Git, pixi et les Visual Studio
Build Tools avec la charge de travail « Développement Desktop en C++ ».

```bat
git clone https://github.com/Pavlishenku/Code-Aster-Bridge.git
cd Code-Aster-Bridge
pixi run --manifest-path asterbridge\windows\pixi.toml -e build build
pixi run --manifest-path asterbridge\windows\pixi.toml -e build package
```

La dernière commande produit une archive à décompresser et un paquet MSI ; ni
l'une ni l'autre ne demande de droits d'administrateur.

## Extension VS Code

L'extension se construit dans son propre répertoire :

```sh
cd editeurs/vs-code-aster
npm ci
npx @vscode/vsce package
```

## Licence

Code Aster Bridge (nom susceptible de changer, *name subject to change*) est
distribué sous licence GPL version 3, comme code_aster et l'extension VS Code
Aster. Les ajouts sont la propriété d'Anas Hafid (copyright 2026). Les scripts
de construction Windows repris de conda-forge conservent leur licence BSD à
trois clauses.