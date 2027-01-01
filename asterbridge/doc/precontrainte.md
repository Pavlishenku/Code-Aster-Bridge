# Précontrainte des poutres : CALC_PRECONT_BARRE, CALC_PERTES_PRECONT

`CALC_PRECONT_BARRE` représente un câble de précontrainte dans un modèle de
poutres (`POU_D_E`, `POU_D_T`) par ses charges équivalentes. La commande
calcule le tracé du câble, sa tension après frottement et après recul
d'ancrage, puis les efforts qu'il exerce sur le béton, élément par élément.
Le résultat est une table au format de `CALC_CHAR_BARRE` : il s'applique par
`AFFE_CHAR_BARRE` et se post-traite par `POST_BARRE`, qui donne les efforts
en tout point des barres.

Les calculs sont faits en Fortran (`op0083`, module
`bibfor/asterbridge/precont_module.F90`).

## Utilisation

```python
TAB = CALC_PRECONT_BARRE(
    MODELE=MO, CARA_ELEM=CARA, CHAM_MATER=CHMAT,
    GROUP_NO="CHEMIN",                 # noeuds ordonnés, de l'ancrage 1 à l'ancrage 2
    TRACE=(
        _F(ABSC=0.0, EZ=0.0, PENTE_Z=-0.12),
        _F(ABSC=10.0, EZ=-0.6),        # pente déduite : parabole raccordée
        _F(ABSC=20.0, EZ=0.0),
    ),
    TENSION_INIT=4.0e6,                # force à la mise en tension (N)
    TYPE_ANCRAGE=("ACTIF", "PASSIF"),
    FROT_COURB=0.2,                    # f (rad⁻¹)
    FROT_LINE=0.0015,                  # phi (m⁻¹)
    RECUL_ANCRAGE=0.006,               # g (m)
    MODULE_CABLE=1.95e11, AIRE_CABLE=0.0028,
)
CH = AFFE_CHAR_BARRE(MODELE=MO, TABLE=TAB)
RES = MECA_STATIQUE(..., EXCIT=(_F(CHARGE=APPUIS), _F(CHARGE=CH)))
EFF = POST_BARRE(RESULTAT=RES, CARA_ELEM=CARA, CHAM_MATER=CHMAT,
                 GROUP_MA="TABLIER", NB_POINT=9, CHARGE_BARRE=_F(TABLE=TAB))
```

### Chemin

Le groupe de noeuds `GROUP_NO` est ordonné, par exemple par
`DEFI_GROUP(CREA_GROUP_NO=_F(OPTION="NOEUD_ORDO", ...))`. Deux noeuds
consécutifs sont reliés par un élément de poutre ; l'abscisse est la somme
des cordes. Le câble va du premier noeud (ancrage 1) au dernier (ancrage 2).
Le chemin peut changer de direction à un noeud : le câble y fait un pli.

### Tracé

`TRACE` donne, en des abscisses strictement croissantes de 0 à la longueur
du chemin, les excentricités `EY` et `EZ` du câble par rapport au centre de
gravité, dans les axes locaux des éléments (orientation de `CARA_ELEM`).
Pour un élément décrit dans le sens contraire du chemin, ses axes sont ceux
du chemin tournés de π autour de z (orientation par défaut d'une poutre
horizontale : `EY` est mesurée selon −y) ou autour de y (orientation par
`VECT_Y` ou `ANGL_VRIL` : `EZ` est mesurée selon −z). Le choix garde l'axe y
du chemin le plus proche de celui de l'élément précédent, ou du premier
élément décrit dans le sens du chemin ; il garde une excentricité constante
du même côté.

Chaque composante est, entre deux points, un polynôme de degré 3 au plus,
construit de gauche à droite à partir des pentes facultatives `PENTE_Y`,
`PENTE_Z` (dérivées par rapport à l'abscisse du chemin) :

- pentes connues aux deux extrémités (données, ou reportées de l'intervalle
  précédent) : interpolation cubique d'Hermite ;
- pente connue à gauche seulement : parabole ; sa pente finale
  2 (e₂ − e₁)/h − e′₁ est reportée sur l'intervalle suivant (chaîne de
  paraboles raccordées) ;
- pente donnée à droite seulement : parabole partant de la droite ;
- aucune pente : segment de droite. Ses extrémités sont des plis du câble
  (déviateurs d'une précontrainte extérieure).

### Tension

Tension après frottement, depuis chaque ancrage actif (la plus grande des
deux si les deux sont actifs) :

P(s) = P₀ exp(−(f θ(s) + φ s))

θ(s) est l'angle cumulé balayé par la tangente du câble dans l'espace,
plis compris. Au droit d'un pli, la perte par frottement est concentrée : la
tension y a deux valeurs, à gauche et à droite. Les notations sont celles de
`DEFI_CABLE_BP` (`FROT_COURB`, `FROT_LINE`) ; l'EN 1992-1-1 (5.45) s'écrit
avec f = μ et φ = μ k.

Recul d'ancrage, ancrage 1 puis ancrage 2 : règle de symétrie du BPEL,
également celle de `DEFI_CABLE_BP`. Sur la longueur de glissement λ, la
tension devient 2 c − P(s), avec c = P(λ) et
∫₀^λ 2 (P − c) ds = g Ep Ap. Si λ dépasse la longueur du câble (un seul
ancrage actif), tout le câble glisse : c = (∫₀^L P ds − g Ep Ap / 2) / L. Si
le glissement s'arrête dans un déviateur, le saut de tension y est réduit.

La tension est représentée de façon linéaire entre les abscisses du câble :

- noeuds du chemin ;
- points du tracé ;
- points d'inflexion du tracé ;
- `NB_SUBD` subdivisions de chaque élément (8 par défaut) ;
- extrémités des longueurs de glissement.

Elle est exacte en ces abscisses, sauf pour le recul d'ancrage, dont
l'intégrale porte sur la tension linéarisée (écart relatif de l'ordre de
(φ h)²/12, h le pas des abscisses).

### Tension donnée par une table

`TABLE_TENSION`, à la place de `TENSION_INIT` et des mots-clés de
frottement et de recul, impose la tension par les lignes `CABLE` d'une table
(colonnes `ABSC` et `TENSION`), en général la table de
`CALC_PERTES_PRECONT` :

```python
TABF = CALC_PRECONT_BARRE(MODELE=MO, CARA_ELEM=CARA, CHAM_MATER=CHMAT,
                          GROUP_NO="CHEMIN", TRACE=..., TABLE_TENSION=PERTES)
```

Les abscisses sont croissantes, de 0 à la longueur du chemin ; une abscisse
répétée marque un saut de tension (valeur à gauche puis à droite). La
tension est linéaire entre les lignes de la table, dont les abscisses
s'ajoutent à celles du câble.

### Charges équivalentes

Avec H = P / √(1 + ey′² + ez′²) la composante de la tension selon l'axe de
l'élément (′ = d/dx local) et F = H (1, ey′, ez′) la force du câble, le
béton reçoit :

- au début de chaque élément F et le moment (T, ez H, −ey H) ; à sa fin −F et
  le moment opposé ;
- à un pli, le saut de F et son moment ;
- le long de l'élément, la force dF/dx et le moment (T′, ez H′, −ey H′) ;

avec T = H (ey ez′ − ez ey′). Comme H est linéaire entre les abscisses du
câble, les forces réparties y sont quadratiques et données exactement. Les
moments répartis sont des paraboles de mêmes valeurs extrêmes et de même
intégrale. Sur une structure isostatique, le béton porte exactement, en ces
abscisses :

N = −H, VY = −H ey′, VZ = −H ez′, MT = −T, MFY = −H ez, MFZ = H ey.

Sur une structure hyperstatique, l'écart à ces valeurs est l'effet
hyperstatique de la précontrainte (EN 1992-1-1, 5.10.7).

### Poutres courbes (`POU_COURBE`)

Un chemin peut traverser des arcs `POU_COURBE` (mailles `SEG3`, abscisse = longueur
d'arc), seuls ou à la suite de poutres droites. Sur un arc, les excentricités sont
mesurées dans les axes locaux de l'arc en chaque point (t, y, z, qui tournent le long de
l'arc à la vitesse ω = n/R) :

r(s) = X(s) + ey y(s) + ez z(s),   r′ = t + ey′ y + ez′ z + ω ∧ e,   F = P r′/‖r′‖

L'angle de frottement θ est celui de la tangente r′/‖r′‖ ; un câble concentrique à l'arc
tourne de s/R. Le béton reçoit le long de l'arc la force dF/ds et le moment e ∧ dF/ds,
et aux abscisses du câble le saut de F et son moment. Entre deux abscisses, ces charges
sont données dans les axes locaux de l'arc par des paraboles qui passent par leurs valeurs
exactes aux deux bouts ; leurs valeurs médianes sont celles qui rendent exactes la
résultante F(b) − F(a) et le moment des charges de l'intervalle. Sur une structure
isostatique, le béton porte donc exactement, aux abscisses du câble, −F et −e ∧ F réduits
à l'axe ; pour un câble d'excentricité constante sans frottement, les charges sont
constantes dans les axes de l'arc et exactes partout, effets hyperstatiques compris.

### Table produite

- Lignes `PONCT`, `REPARTIE` et `NODALE` : identiques à celles de
  `CALC_CHAR_BARRE`.
- Une ligne `CABLE` par abscisse du câble (deux au droit d'un saut de
  tension, valeur à gauche puis à droite), avec les colonnes :
  - `ABSC` ;
  - `EY`, `EZ` ;
  - `ALPHA` (angle cumulé θ) ;
  - `TENSION_FROT` (après frottement) ;
  - `TENSION` (après recul).

## Limites

- **Éléments** : poutres droites `POU_D_E` et `POU_D_T`, aux conditions de
  `CALC_CHAR_BARRE` (section constante, centre de cisaillement non
  excentré), et poutres courbes `POU_COURBE`.
- **Arcs avec frottement ou excentricité variable** : entre deux abscisses du câble, la
  répartition des charges est parabolique ; les efforts du béton sont exacts aux abscisses
  du câble d'une structure isostatique, approchés entre elles et sur une structure
  hyperstatique. L'écart est d'ordre 2 en 1/`NB_SUBD` : sur un arc bi-encastré en quart
  de cercle de quatre éléments, avec frottement et excentricité parabolique dans le plan,
  il vaut 4,3e-3 avec 16 subdivisions par élément, 1,1e-3 avec 32, 2,7e-4 avec 64.
- **Pertes** : calculées à part par `CALC_PERTES_PRECONT`, puis appliquées
  par `TABLE_TENSION`.
- **Glissement** : le recul d'un câble tendu aux deux extrémités ne doit pas
  dépasser le point de tension minimale.
- **Tracé en 3D** : pour un tracé courbe dans les deux directions, l'angle θ
  est la somme des angles entre tangentes successives aux abscisses du
  câble. Il est exact pour un tracé plan.

# Pertes de précontrainte : CALC_PERTES_PRECONT

`CALC_PERTES_PRECONT` calcule, en chaque ligne `CABLE` de la table d'un
câble de `CALC_PRECONT_BARRE`, les pertes par déformation instantanée du
béton et les pertes différées de l'EN 1992-1-1. Les contraintes du béton au
niveau du câble viennent des efforts intérieurs d'une table de
`POST_BARRE`. La table produite s'applique par
`CALC_PRECONT_BARRE(TABLE_TENSION=...)`.

C'est la méthode simplifiée de l'EN (section homogène, câble équivalent),
utile au prédimensionnement. Pour un ouvrage, les pertes se calculent sur le
modèle lui-même : câbles adhérents (`DEFI_CABLE_BP` sur poutres), fluage et
retrait des fibres de béton, relaxation des câbles, calcul pas à pas
(`doc/cable_bp_poutres.md`).

Les calculs sont faits en Fortran (`op0084`).

## Utilisation

```python
CAB = CALC_PRECONT_BARRE(..., TENSION_INIT=5.0e6, TYPE_ANCRAGE=("ACTIF", "PASSIF"))
EFF = POST_BARRE(RESULTAT=RES, CARA_ELEM=CARA, CHAM_MATER=CHMAT,
                 GROUP_MA="TABLIER", CHARGE_BARRE=_F(TABLE=CAB))
PERTES = CALC_PERTES_PRECONT(
    MODELE=MO, CARA_ELEM=CARA, CHAM_MATER=CHMAT,
    GROUP_NO="CHEMIN", TABLE=CAB,
    AIRE_CABLE=3.6e-3, MODULE_CABLE=1.95e11,
    PERTE_ELAS=_F(TABLE=EFF, NB_CABLE=3, E_BETON=3.0e10),
    PERTE_DIFF=_F(TABLE=EFF_QP, E_BETON=3.6e10, FLUAGE=2.0, RETRAIT=-3.0e-4,
                  CLASSE_RELAX=2, RHO_1000=2.5, F_PRG=1.86e9, DUREE=5.0e5),
)
```

## Calcul

- **Contrainte du béton au niveau du câble** (compression négative), dans
  les axes locaux de l'élément du chemin, avec N, MFY, MFZ interpolés
  linéairement entre les stations de `POST_BARRE` de l'élément :

  σc = N/A + MFY ez/IY − MFZ ey/IZ

  Une ligne au droit d'un noeud appartient à l'élément qui suit. Sur un arc
  `POU_COURBE`, A, IY et IZ sont ceux de la section à l'abscisse du câble (section
  variable comprise). Les
  stations de `POST_BARRE` doivent encadrer chaque abscisse du câble
  (`NB_POINT` ou `ABSC_REL`) ; à défaut, la commande s'arrête.
- **Raccourcissement élastique** (`PERTE_ELAS`, 5.10.5.1 (2)), câbles tendus
  successivement, perte moyenne d'un câble :

  ΔPel = Ap Ep (n − 1)/(2 n) (−σc)/Ecm(t)

  avec n = `NB_CABLE` et σc dû à la précontrainte des n câbles et aux
  actions présentes à la mise en tension.
- **Pertes différées** (`PERTE_DIFF`, 5.10.6 (2), expression 5.46), à
  partir de la tension après pertes instantanées :

  ΔP = Ap (|εcs| Ep + 0,8 Δσpr + Ep/Ecm φ (−σc,QP)) /
       (1 + Ep/Ecm Ap/Ac (1 + Ac ez²/IY + Ac ey²/IZ)(1 + 0,8 φ))

  La relaxation Δσpr est donnée (`DELTA_SIGMA_PR`) ou calculée par
  l'expression 3.28 à 3.30 de la classe (`CLASSE_RELAX`), de ρ1000
  (`RHO_1000`, en %), de fpk (`F_PRG`) et de la durée (`DUREE`, en heures),
  pour σpi = P/Ap après pertes instantanées. φ et εcs sont ceux de
  `CALC_LOI_DIFFEREE`.

## Table produite

Une ligne `CABLE` par ligne du câble : `ABSC`, `EY`, `EZ`, `TENSION_INIT`,
`SIGMA_C_INIT`, `PERTE_ELAS`, `TENSION_INST`, `SIGMA_C_QP`, `PERTE_RELAX`,
`PERTE_DIFF` et `TENSION` (tension finale). Les pertes sont des forces,
positives pour une perte.

## Limites

- **Pertes indépendantes** : la contrainte σc,QP vient d'un calcul donné ;
  pour tenir compte de la baisse de la précontrainte, on peut itérer (calcul
  avec `TABLE_TENSION`, nouveau `POST_BARRE`, nouvelles pertes).
- **Méthode simplifiée de l'EN** : section homogène du béton (Ac, IY, IZ de
  `CARA_ELEM`), un câble équivalent ; pas de phasage. Le calcul pas à pas
  du fluage relève des lois de `CALC_LOI_DIFFEREE` et du phasage.
- **Prétension et valeurs caractéristiques** : hors de cette commande ; voir
  `CALC_PRETENSION` (`cable_bp_poutres.md`) et `FOURCHETTE` de
  `CALC_COMB_EUROCODE` (`combinaisons.md`).
