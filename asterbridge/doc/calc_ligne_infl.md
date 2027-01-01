# CALC_LIGNE_INFL

Lignes d'influence d'une structure linéaire pour une force unitaire parcourant
un chemin de roulement.

## Principe

La force unitaire, de direction `DIRECTION`, est placée successivement sur
chaque noeud du groupe `GROUP_NO`, dans l'ordre du groupe. La matrice de
rigidité est factorisée une seule fois ; les seconds membres de toutes les
positions sont résolus par blocs. Le résultat est un `evol_elas` dont chaque
numéro d'ordre correspond à une position de la force :

| Contenu | Signification |
|---|---|
| `INST` | abscisse curviligne du noeud chargé (somme des cordes entre noeuds consécutifs, 0 au premier noeud) |
| `DEPL` | champ de déplacement |
| `REAC_NODA` | réactions d'appui, convention de CALC_CHAMP (K.u − F), déduites des multiplicateurs de Lagrange |

Les efforts généralisés s'obtiennent par `CALC_CHAMP(CONTRAINTE='EFGE_ELNO')` :
la charge étant nodale, ils sont exacts à partir des déplacements. Une ligne
d'influence est une fonction de `INST` extraite par `RECU_FONCTION`.

## Syntaxe

```python
LINF = CALC_LIGNE_INFL(
    MATR_RIGI=RIGI,            # matr_asse_depl_r, appuis par AFFE_CHAR_MECA (Lagrange)
    CHAM_MATER=CHMAT,          # facultatif, requis pour CALC_CHAMP ensuite
    CARA_ELEM=CARA,            # facultatif, requis pour les poutres
    GROUP_NO="CHEMIN",         # noeuds ordonnés du chemin (DEFI_GROUP, OPTION='NOEUD_ORDO')
    DIRECTION=(0.0, 0.0, -1.0),  # défaut : force verticale descendante
    SOLVEUR=_F(...),           # facultatif, comme MECA_STATIQUE
    INFO=1,
)
LINF = CALC_CHAMP(reuse=LINF, RESULTAT=LINF, CONTRAINTE="EFGE_ELNO")
MB = RECU_FONCTION(RESULTAT=LINF, NOM_CHAM="EFGE_ELNO", NOM_CMP="MFY",
                   GROUP_MA="E20", GROUP_NO="B")
RA = RECU_FONCTION(RESULTAT=LINF, NOM_CHAM="REAC_NODA", NOM_CMP="DZ", GROUP_NO="A")
```

## Lignes exactes entre les noeuds (`EFFET`, Müller-Breslau)

Avec `EFFET`, la commande produit une table de lignes d'influence exactes en
tout point des poutres du chemin, et non plus seulement aux noeuds. Chaque
effet demande une seule résolution, quel que soit le nombre de positions :

- **principe de Müller-Breslau** : l'effet E dû à une force unitaire placée en
  p vaut le déplacement en p, dans la direction `DIRECTION`, d'une solution
  adjointe a = K⁻¹g, où g est le chargement conjugué de l'effet (force unitaire
  pour un déplacement, déplacement unitaire de l'appui pour une réaction,
  discontinuité unitaire de la section pour un effort) ;
- **entre les noeuds**, la déformée de chaque poutre sous les déplacements
  d'extrémité de a est évaluée exactement (Euler-Bernoulli, ou Timoshenko
  avec les aires de cisaillement de `CARA_ELEM`) ; pour un effort, le terme
  local de la poutre encastrée chargée à l'intérieur de la poutre de la
  section s'y ajoute ;
- **discontinuité** : quand la force franchit la section d'un effort N, VY ou
  VZ, la ligne saute de la valeur de la force. La table porte alors deux
  lignes à la même abscisse, la valeur avant la section puis après, dans
  l'ordre du chemin.

| Mot-clé | Signification |
|---|---|
| `NOM` | nom de la colonne de la table |
| `NOM_CHAM` | `DEPL` (déplacement d'un noeud), `REAC_NODA` (réaction, convention de `CALC_CHAMP`), `EFGE` (effort généralisé d'une poutre) |
| `GROUP_NO`, `NOM_CMP` | pour `DEPL` et `REAC_NODA` : le noeud et la composante (`DX` à `DRZ`) |
| `GROUP_MA`, `GROUP_NO` ou `ABSC`, `NOM_CMP` | pour `EFGE` : la maille de poutre, la section (un de ses noeuds, ou son abscisse locale depuis le premier noeud de la maille) et la composante (`N`, `VY`, `VZ`, `MT`, `MFY`, `MFZ`) |
| `NB_POINT` | nombre d'intervalles par poutre du chemin dans la table (défaut 10) |

Les efforts suivent la convention de `EFGE_ELNO` : effort exercé sur la partie
de la poutre située avant la section (abscisses locales inférieures) par la
partie située au-delà. Ainsi `MFY` est l'opposé du moment fléchissant usuel
d'une poutre portant des charges descendantes. `CHAM_MATER` et `CARA_ELEM` sont
requis.

```python
TE = CALC_LIGNE_INFL(
    MATR_RIGI=RIGI, CHAM_MATER=CHMAT, CARA_ELEM=CARA, GROUP_NO="CHEMIN",
    EFFET=(
        _F(NOM="RA", NOM_CHAM="REAC_NODA", GROUP_NO="A", NOM_CMP="DZ"),
        _F(NOM="MB", NOM_CHAM="EFGE", GROUP_MA="E2", GROUP_NO="B", NOM_CMP="MFY"),
        _F(NOM="VM", NOM_CHAM="EFGE", GROUP_MA="E2", ABSC=2.0, NOM_CMP="VZ"),
    ),
    NB_POINT=20,
)
TAB = CALC_TRAFIC(LIGNE_INFL=_F(TABLE=TE, NOM_PARA="VM"), CHARGE=...)
```

La table se passe directement à `CALC_TRAFIC` (`LIGNE_INFL=_F(TABLE=...,
NOM_PARA=...)`), qui tient compte des deux valeurs d'une discontinuité. Une
fonction code_aster ne peut pas porter deux ordonnées à la même abscisse :
`RECU_FONCTION` ou `CALC_FONC_INTERP` sur cette table échouent à une
discontinuité.

Avec `DETAIL='OUI'`, `CALC_TRAFIC` donne alors les charges du placement
retenu à leurs positions réelles ; `CALC_CHAR_BARRE` (`TRAFIC`) les applique
dans les poutres et `POST_BARRE` donne l'effet dans la section
(`calc_trafic.md`, `charges_barres.md`).

## Charge thermique mobile (`CHARGE`)

Avec `EFFET`, `CHARGE` remplace la force par une action thermique unitaire
appliquée en un point de l'axe des poutres du chemin :

| `CHARGE` | Action en x |
|---|---|
| `FORCE` (défaut) | force unitaire `DIRECTION` |
| `TEMP` | 1 °C sur une longueur unité (allongement α) |
| `GRAD_Y`, `GRAD_Z` | gradient de 1 °C/m selon l'axe local y ou z, sur une longueur unité (rotation α) |

L'effet d'une distribution T(x) est l'intégrale de la ligne multipliée par T(x).
La ligne est obtenue par la même solution adjointe : α fois l'effort normal ou
le moment fléchissant de cette solution. Elle est exacte entre les noeuds.

## Sur la rigidité tangente d'un état non linéaire

Pour une structure en grands déplacements (ponts suspendus, haubans), la
matrice `MATR_RIGI` peut être la rigidité tangente d'un état d'équilibre de
`STAT_NON_LINE`, assemblée par `CALC_MATR_TANG`. Les efforts linéarisés
s'obtiennent alors par `CALC_EFFORT_TANG`, et non par `CALC_CHAMP` sur le
résultat de `CALC_LIGNE_INFL`, qui supposerait un comportement linéaire.
Voir `calc_matr_tang.md`.

## Limites

- Les conditions aux limites sont dualisées (`AFFE_CHAR_MECA`, `DDL_IMPO`)
  ou éliminées (`AFFE_CHAR_CINE`, `CHAR_CINE` d'`ASSEMBLAGE`), les deux
  pouvant coexister ; les valeurs imposées doivent être nulles (une valeur
  non nulle est un chargement, pas une ligne d'influence). Réactions : par
  les multiplicateurs de Lagrange sur les conditions dualisées, par
  K(e, :)·u − F(e) sur les lignes éliminées (la matrice assemblée garde
  leurs termes hors diagonale ; matrice symétrique).
- Sans `EFFET`, la force n'occupe que les noeuds du chemin : entre deux noeuds,
  la ligne extraite par `RECU_FONCTION` est interpolée linéairement et le pas
  du maillage du chemin fixe la finesse de la ligne. Avec `EFFET`, la ligne est
  exacte entre les noeuds ; la table l'échantillonne à `NB_POINT` intervalles
  par poutre, plus les noeuds et la section, et `CALC_TRAFIC` l'interpole
  linéairement entre ces points : augmenter `NB_POINT` si la courbure entre
  deux noeuds compte pour le placement.
- `EFFET` : chemin formé de poutres droites à deux noeuds (`POU_D_E`,
  `POU_D_T`), section constante par maille ; la force ne s'applique qu'aux
  mailles du chemin.
- Maillages parallèles (`ParallelMesh`) non pris en charge.
