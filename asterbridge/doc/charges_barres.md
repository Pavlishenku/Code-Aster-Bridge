# Charges en travée des poutres : CALC_CHAR_BARRE, AFFE_CHAR_BARRE, POST_BARRE

code_aster applique les charges réparties sur des éléments entiers
(`FORCE_POUTRE`) et donne les efforts aux noeuds des éléments. Ces trois
commandes ajoutent :

- les charges ponctuelles (forces et moments) en une abscisse quelconque
  d'une barre ;
- les charges réparties uniformes, linéaires ou paraboliques sur un
  intervalle quelconque, à cheval sur plusieurs éléments ;
- les efforts intérieurs et les déplacements en tout point des barres,
  charges en travée comprises.

Les calculs sont faits en Fortran (`op0005`, `op0011`, modules
`bibfor/asterbridge/barre_module.F90` et `barre_aster_module.F90`).
`AFFE_CHAR_BARRE` est une macro-commande Python qui ne fait qu'affecter des
forces nodales.

## Principe

Pour chaque élément chargé, `CALC_CHAR_BARRE` calcule les efforts
d'encastrement parfait exacts de la barre sous ses charges en travée : la
méthode des forces sur la console, avec intégration exacte de l'équilibre et
de la cinématique (Euler-Bernoulli pour `POU_D_E`, Timoshenko pour
`POU_D_T`, souplesse d'effort tranchant AY / (G A) et AZ / (G A) comme
l'élément). Leurs opposés, ramenés aux axes globaux et sommés par noeud, sont
les forces nodales équivalentes. Appliquées par `AFFE_CHAR_BARRE`, elles
donnent les déplacements nodaux exacts : les éléments `POU_D_E` et `POU_D_T`
sont exacts pour une poutre droite prismatique.

`POST_BARRE` reconstruit l'état en tout point. L'effort au noeud 1 est celui
de l'élément (`SIEF_ELGA`, premier point : −K u) augmenté de l'effort
d'encastrement des charges en travée, et le déplacement au noeud 1 vient de
`DEPL`. L'équilibre et la cinématique sont alors intégrés jusqu'à chaque
station. La valeur obtenue est exacte pour les charges polynomiales :
intégrations de Gauss à 3 et 4 points entre les extrémités des charges.

## CALC_CHAR_BARRE

```python
TAB = CALC_CHAR_BARRE(
    MODELE=MO, CARA_ELEM=CARA, CHAM_MATER=CHMAT,
    FORCE_PONCT=(
        # abscisse curviligne le long d'un chemin (groupe de noeuds ordonné)
        _F(GROUP_NO="CHEMIN", ABSC=3.0, FZ=-1.0e5),
        # abscisse relative dans chaque maille d'un groupe
        _F(GROUP_MA="CONSOLE", ABSC_REL=0.6, MY=5.0e4, REPERE="LOCAL"),
    ),
    FORCE_REPARTIE=(
        # 1 valeur : uniforme ; 2 : linéaire (début, fin) ;
        # 3 : parabolique (début, milieu, fin)
        _F(GROUP_NO="CHEMIN", ABSC_DEBUT=2.0, ABSC_FIN=8.0, FZ=(-2.0e4, -4.0e4)),
        _F(GROUP_NO="RAMPE", REPERE="PROJETE", FZ=-1.0e4),
        _F(GROUP_MA="TABLIER", ABSC_REL_DEBUT=0.0, ABSC_REL_FIN=1.0, FZ=(0.0, -3.0e4, 0.0)),
    ),
)
```

- **Chemin (`GROUP_NO`)** : groupe de noeuds ordonné, par exemple créé par
  `DEFI_GROUP(CREA_GROUP_NO=_F(OPTION="NOEUD_ORDO", ...))`. Deux noeuds
  consécutifs doivent être reliés par un élément de poutre, dans un sens ou
  dans l'autre. L'abscisse est la somme des cordes. Une charge répartie
  définie sur un intervalle du chemin garde sa loi (linéaire ou
  parabolique) en abscisse du chemin, d'un élément à l'autre. Sans
  `ABSC_DEBUT` ni `ABSC_FIN`, elle couvre tout le chemin.
- **Mailles (`GROUP_MA`)** : la charge est appliquée à chaque maille du
  groupe, en abscisse relative depuis son noeud 1.
- **Repère** :
  - `GLOBAL` (défaut) : composantes dans les axes globaux.
  - `LOCAL` : composantes dans les axes locaux de l'élément (orientation de
    `CARA_ELEM`).
  - `PROJETE` : intensités par unité de longueur projetée sur le plan
    normal à chaque axe global. Par exemple, une charge verticale donnée
    par mètre horizontal.
- **Composantes** : `FX`, `FY`, `FZ` (forces) et `MX`, `MY`, `MZ` (moments),
  ponctuels ou répartis.
- **Résultat** : une table, avec
  - une ligne `PONCT` ou `REPARTIE` par morceau de charge, élément et
    composante locale (`NUME_MAILLE`, `COMPOSANTE`, `ABSC_DEBUT`,
    `ABSC_FIN` en abscisse locale depuis le noeud 1, `VALE_DEBUT`,
    `VALE_MILIEU`, `VALE_FIN`) ;
  - une ligne `NODALE` par noeud chargé (`NUME_NOEUD`, de `FX` à `MZ` en
    axes globaux). `INFO=2` imprime les efforts d'encastrement locaux de
    chaque élément.

### Placement de trafic (`TRAFIC`)

```python
TRA = CALC_TRAFIC(LIGNE_INFL=_F(TABLE=TE, NOM_PARA="M5"), CHARGE=..., DETAIL="OUI")
TAB = CALC_CHAR_BARRE(
    MODELE=MO, CARA_ELEM=CARA, CHAM_MATER=CHMAT,
    TRAFIC=_F(TABLE=TRA, LIGNE="M5", CHARGE="LM71",
              EXTREMUM="MAX",               # défaut ; ou "MIN"
              GROUP_NO="CHEMIN",            # chemin de CALC_LIGNE_INFL
              DIRECTION=(0.0, 0.0, -1.0),   # défaut, normée
              COEF=1.0),
)
```

Les lignes de détail de `CALC_TRAFIC` (`DETAIL='OUI'`) de la ligne, de la
charge et de l'extrême donnés deviennent des charges en travée le long du
chemin : forces `FORCE` à `ABSC`, charges uniformes `FORCE_REPARTIE` sur
[`ABSC`, `ABSC_FIN`], selon `DIRECTION` en axes globaux et multipliées par
`COEF`. Sur une ligne exacte de `CALC_LIGNE_INFL` (`EFFET`), ce sont les
positions réelles du placement ; sur une ligne nodale, les forces aux
noeuds. Les lignes d'une surface (`ORDONNEE`) sont ignorées.

### Poutres courbes (`POU_COURBE`)

Un chemin peut traverser des arcs `POU_COURBE` (mailles `SEG3` dont les deux nœuds
d'extrémité sont des nœuds consécutifs du chemin ; le nœud milieu n'en fait pas partie) :
l'abscisse y est la longueur d'arc, et `ABSC_REL` d'un groupe de mailles est rapportée à
la longueur de l'arc. Sur ces mailles, les morceaux de charge gardent le repère de leurs
valeurs (colonne `REPERE` de la table : `GLOBAL`, `LOCAL` pour les axes locaux de l'arc
en chaque point, `PROJETE`) au lieu d'être tournés dans les axes de la maille, puisque
ceux-ci tournent le long de l'arc ; une charge globale uniforme reste ainsi uniforme. Les
forces nodales équivalentes sont celles de l'élément (`pco_loadvec` : intégrales exactes
de la souplesse de l'arc), et `POST_BARRE` relit la colonne `REPERE`. Une charge `PROJETE`
de composante k vaut q √(1 − t_k²) par unité de longueur d'arc, t la tangente.

## AFFE_CHAR_BARRE

```python
CH = AFFE_CHAR_BARRE(MODELE=MO, TABLE=TAB)
RES = MECA_STATIQUE(MODELE=MO, CHAM_MATER=CHMAT, CARA_ELEM=CARA,
                    EXCIT=(_F(CHARGE=APPUIS), _F(CHARGE=CH)))
```

Les lignes `NODALE` sont appliquées en `FORCE_NODALE`. Un groupe de noeuds
`_BARRE_nnnnnn` par noeud chargé est ajouté au maillage. Les bimoments
nodaux équivalents des éléments `POU_D_TGV` (colonne `BX`, degré de liberté
`GRX`), que `FORCE_NODALE` ne connaît pas, sont appliqués par un champ aux
noeuds (`VECT_ASSE`) dans le même chargement.

## POST_BARRE

```python
STA = POST_BARRE(
    RESULTAT=RES, CARA_ELEM=CARA, CHAM_MATER=CHMAT,
    GROUP_MA="TABLIER",
    NB_POINT=11,                    # ou ABSC_REL=(0.0, 0.25, 0.5, ...)
    CHARGE_BARRE=_F(TABLE=TAB, COEF=1.0),   # NUME_ORDRE=... pour restreindre
    CHARGE_CALCUL="OUI",            # charges du calcul dans les éléments ("NON" possible)
    REPERE="GLOBAL",                # axes des déplacements ; "LOCAL" possible
)
```

- **Table produite** : une ligne par numéro d'ordre, maille et station :
  `NUME_ORDRE`, `NUME_MAILLE`, `ABSC` (abscisse locale depuis le noeud 1),
  `COOR_X/Y/Z` (position non déformée), efforts `N`, `VY`, `VZ`, `MT`,
  `MFY`, `MFZ` (axes locaux, convention des efforts généralisés de
  code_aster), déplacements `DX` … `DRZ`.
- **Charges ponctuelles** : à la station d'une charge ponctuelle, les
  efforts sont la limite à gauche ; ils sont la limite à droite au noeud 1.
- **`CHARGE_BARRE`** : décrit les charges en travée appliquées dans le
  calcul, avec leur coefficient. Une charge appliquée avec `FONC_MULT` = 2
  se post-traite avec `COEF=2`.
- **`CHARGE_CALCUL`** (défaut `OUI`) : les charges que le calcul applique
  à l'intérieur des éléments sont relues dans le résultat, pour chaque numéro
  d'ordre, avec leur fonction multiplicatrice à l'instant du numéro d'ordre :
  - `FORCE_POUTRE` réelle (constante sur l'élément) ou fonction de X, Y, Z,
    INST (évaluée aux noeuds, linéaire entre eux, comme l'élément), en axes
    globaux ou locaux, forces et moments répartis ;
  - `PESANTEUR` : ρ A g selon la direction de la charge (ρ de `ELAS`) ;
  - dilatation thermique (variable de commande `TEMP`) : déformation
    ε_th = α (T − T_réf), moyennes aux points de Gauss de l'élément, ajoutée à
    la cinématique axiale ; l'effort normal de `SIEF_ELGA` la contient déjà.

  Les autres charges agissant à l'intérieur des éléments (`FORCE_POUTRE` de
  type `VENT`, `PRE_EPSI`, `ROTATION`) déclenchent l'alarme `BARRE_32` et ne
  sont pas prises en compte entre les noeuds.
- **Contrôle de cohérence** : le déplacement intégré jusqu'au noeud 2 est
  comparé à `DEPL`. Un écart relatif supérieur à `PRECISION` (1e-6 par
  défaut) déclenche une alarme. Il signale une section ou un matériau
  différents de ceux du calcul.

## Conditions d'emploi

- Éléments `POU_D_E`, `POU_D_T`, `POU_D_TGV` et `POU_COURBE`, matériau `ELAS` constant.
- **Poutres courbes (`POU_COURBE`)** : l'effort appliqué au nœud 2 de l'élément est
  calculé à partir des déplacements nodaux et des charges intérieures à l'élément,
  p2 = K22 (Gᵀ d − dq − de) ; les efforts aux stations sont ceux de l'équilibre exact de
  l'arc, S(s) = J(s) p2 + S0(s), et les déplacements ceux du travail virtuel de charges
  unitaires à la station, w(s) = [u1 + θ1 × (X(s) − X1) ; θ1] + ∫₀ˢ J(x, X(s))ᵀ (C S + e) dx,
  avec la souplesse C de la section (section variable comprise) et les déformations
  imposées e. Le déplacement intégré jusqu'au nœud 2 est comparé à `DEPL` (alarme
  `BARRE_19`).
  - `ABSC` est l'abscisse curviligne depuis le nœud 1 et `COOR_X/Y/Z` le point de l'arc ;
    avec `REPERE='LOCAL'`, les déplacements sont donnés dans les axes locaux de l'arc à
    la station.
  - Charges du calcul relues comme l'élément les applique : `FORCE_POUTRE` réelle
    (globale ou locale) ou fonction de X, Y, Z, DX, DY, DZ, INST (évaluée au point de
    l'arc), `PESANTEUR`, `PRE_EPSI` réel ou fonction de X, Y, Z, INST (`EPX`, `KY`,
    `KZ`, un seul chargement par fonctions et par maille), dilatation thermique ;
    chacune avec sa fonction multiplicatrice.
  - Lignes des tables `CHARGE_BARRE` : abscisses le long de l'arc, composantes dans les
    axes locaux de l'arc au point de la charge.
- **Torsion non uniforme (`POU_D_TGV`)** : la torsion en travée est la
  solution de Vlasov EIw θ'''' − GJ θ'' = m. Le taux de torsion φ = θ' est
  obtenu par la fonction de Green de EIw φ'' − GJ φ = −T, avec les taux de
  torsion nodaux `GRX` du calcul (nuls pour les forces d'encastrement :
  gauchissement bloqué aux deux extrémités, comme les charges équivalentes
  de l'élément) ; θ s'en déduit par l'équilibre intégré
  θ(x) = θ(0) + ∫T/GJ + (B(x) − B(0))/GJ. Les noyaux sont écrits en
  exponentielles décroissantes : pas de dépassement pour k L grand, pas de
  perte de chiffres pour k L petit. La flexion est celle de Timoshenko.
  - `CALC_CHAR_BARRE` donne en plus, dans la colonne `BX` des lignes
    `NODALE`, les bimoments nodaux équivalents.
  - `POST_BARRE` ajoute les colonnes `GRX` (θ') et `BX` (bimoment EIw θ'') ;
    `MT` reste le moment de torsion total.
  - `SIEF_ELGA` de `POU_D_TGV` est donné aux points de Gauss : l'effort au
    noeud 1 de l'élément non chargé est reconstruit à partir des
    déplacements et des taux de torsion nodaux ; le contrôle de cohérence
    compare `SIEF_ELGA` aux trois points de Gauss à cette solution (alarme
    `BARRE_35`).
  - Section constante seulement (`BARRE_34` sinon).
- **Centre de cisaillement excentré** (`EY`, `EZ` de `AFFE_CARA_ELEM`) :
  code_aster les définit comme les coordonnées du centre de gravité depuis le
  centre de cisaillement (c'est ce que donne `POST_ELEM` `CARA_POUTRE`) ; le
  centre de cisaillement est donc en (−EY, −EZ) dans les axes locaux. Les
  charges sont appliquées sur la ligne des centres de gravité. La solution en
  travée intègre la flexion de la ligne des centres de cisaillement et la
  torsion de Saint-Venant autour d'elle (couple MT + zs VY − ys VZ), puis
  ramène les déplacements au centre de gravité (v + zs θ, w − ys θ). Les
  efforts restent ceux de code_aster : `MT` est le moment de torsion autour
  de l'axe des centres de gravité. Le gauchissement gêné est traité pour
  `POU_D_TGV` (ci-dessus), pas pour `POU_D_TG`.
- **Sections variables** (`VARI_SECT` de `AFFE_CARA_ELEM`) : la solution en
  travée intègre la souplesse le long de la poutre avec les lois de la
  rigidité de l'élément de code_aster : une propriété P varie comme
  P(x) = (P1^(1/n) + (P2^(1/n) − P1^(1/n)) x/L)^n, avec n = 2 pour A et les
  aires de cisaillement et n = 4 pour IY, IZ et JX en `HOMOTHETIQUE`, et
  n = 1, 1, 3, 3 pour A, IY, IZ et JX en `AFFINE`. Les forces nodales
  équivalentes de `CALC_CHAR_BARRE` et les valeurs aux stations sont alors
  exactes pour ces lois.
  - `HOMOTHETIQUE` reproduit la géométrie d'une section dont toutes les
    dimensions varient linéairement.
  - `AFFINE` : pour un rectangle de hauteur HZ variable, la géométrie donne
    IY cubique et IZ linéaire, alors que l'élément de code_aster applique
    l'inverse. Les résultats suivent l'élément ; l'écart à la géométrie est
    celui du calcul code_aster lui-même (voir la feuille de route).
  - Les charges du calcul (`CHARGE_CALCUL`) sur une poutre à section
    variable ne sont pas reproduites entre les noeuds : le vecteur des
    charges réparties de l'élément (`ptfop1`) est approché pour ces
    sections ; elles déclenchent l'alarme `BARRE_33` et sont à décrire par
    `CALC_CHAR_BARRE`.
- Résultats `evol_elas` ou `mult_elas` contenant `SIEF_ELGA` et `DEPL`.
- **Charges du calcul** (`CHARGE_CALCUL`) : `ALPHA` constant (la
  dilatation d'un `ALPHA` fonction de la température n'est pas reproduite) ;
  les charges `VENT`, `PRE_EPSI` et `ROTATION` ne sont pas vues entre les
  noeuds (alarme `BARRE_32`) : à décrire par `CALC_CHAR_BARRE`.
