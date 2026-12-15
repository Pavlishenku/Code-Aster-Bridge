# CALC_SURF_INFL

Surfaces d'influence d'une structure linéaire (dalle, grillage de poutres) :
force unitaire posée successivement sur chaque noeud d'une grille du tablier.

## Principe

Même calcul que `CALC_LIGNE_INFL` (opérateur Fortran `op0198` commun) : une
seule factorisation, une résolution par position de la force, déplacements
(`DEPL`) et réactions (`REAC_NODA`) stockés dans un `evol_elas`. Seule
différence : `INST` est le **rang** du noeud chargé dans le groupe
`GROUP_NO` (1, 2, …), et non une abscisse curviligne. L'ordre du groupe est
libre ; les noeuds n'ont pas à former un chemin.

Une surface d'influence est une fonction du rang extraite par
`RECU_FONCTION` (déplacement, réaction) ou après `CALC_CHAMP` (efforts
généralisés `EFGE_ELNO`). `CALC_TRAFIC` y associe les coordonnées des
noeuds du même groupe pour placer les charges (mot-clé `SURFACE_INFL`).

## Syntaxe

```python
SURF = CALC_SURF_INFL(
    MATR_RIGI=RIGI,          # appuis dualisés (AFFE_CHAR_MECA)
    CHAM_MATER=CHMAT,
    CARA_ELEM=CARA,
    GROUP_NO="GRILLE",       # noeuds chargés, rang = position dans le groupe
    DIRECTION=(0.0, 0.0, -1.0),
)
WC = RECU_FONCTION(RESULTAT=SURF, NOM_CHAM="DEPL", NOM_CMP="DZ", GROUP_NO="C")
```

## Coût

Une résolution par noeud de la grille, par blocs de seconds membres (MUMPS) ;
les champs de toutes les positions sont conservés. Pour une grande dalle,
limiter la grille à la zone roulable avec un pas de l'ordre de la dimension
des empreintes de roues.
