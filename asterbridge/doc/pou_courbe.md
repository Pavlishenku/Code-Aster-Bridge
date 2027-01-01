# Modélisation `POU_COURBE` : poutre en arc de cercle, souplesse exacte

`POU_COURBE` (élément `MECA_POU_COURBE`) est une poutre en arc de cercle à 6 degrés de
liberté par nœud extrême (DX, DY, DZ, DRX, DRY, DRZ). Sa rigidité est obtenue par la
méthode des forces : la matrice de souplesse est l'intégrale exacte, sur l'arc, de
l'énergie de l'effort normal, des deux efforts tranchants, du couple de torsion et des
deux moments de flexion. Un seul élément donne la solution nodale exacte d'un arc chargé à
ses extrémités, quels que soient son rayon et son ouverture ; aucun maillage fin n'est
nécessaire pour représenter la courbure.

code_aster proposait jusqu'à sa version 16 un élément courbe (`POU_C_T`), retiré depuis.
`POU_COURBE` est un élément nouveau, de formulation différente (intégrales exactes, effort
tranchant, centre de cisaillement excentré, section variable).

## Maille et repère local

- Maille `SEG3` : l'arc est le cercle qui passe par les nœuds extrêmes 1 et 2 et par le
  nœud milieu 3. Le nœud milieu ne porte pas de degré de liberté ; il ne sert qu'à la
  géométrie (et aux résultats `EFGE_ELNO`, `DEGE_ELNO`, calculés en ce point). Trois nœuds
  alignés donnent une poutre droite.
- Repère local en un point d'abscisse angulaire φ de l'arc (ouverture Θ) : x est la
  tangente, z la normale au plan de l'arc, y = z ∧ x. Pour un arc décrit dans le sens
  trigonométrique dans le plan XY, y est le rayon dirigé vers le centre. Le repère est
  celui de la corde tourné de φ − Θ/2 autour de z ; `ANGL_VRIL` et `VECT_Y`
  (`AFFE_CARA_ELEM` / `ORIENTATION`) font tourner la section autour de la tangente,
  comme pour une poutre droite.

## Formulation

Les inconnues sont les six efforts p2 au nœud 2. En un point de l'arc, les efforts
généralisés valent S(s) = J(s) p2 + S0(s), où J(s) transporte p2 du nœud 2 au point
courant et S0(s) est la part des charges réparties entre le point et le nœud 2. Avec C(s)
la souplesse de la section :

    F = ∫ J(s)ᵀ C(s) J(s) ds,       K22 = F⁻¹,       K = G K22 Gᵀ

où G exprime l'équilibre de l'élément (efforts au nœud 1 en fonction de p2). Les
intégrales sont calculées par une quadrature de Gauss à 16 points par élément, exacte pour
les intégrandes trigonométriques d'un arc d'ouverture usuelle (écart ≤ 1e-13 jusqu'à un
quart de cercle) et pour une section variable polynomiale.

- **Souplesse de section** : N/EA, VY·AY/GA, VZ·AZ/GA, MT/GJ, MFY/EIY, MFZ/EIZ (Timoshenko
  si `AY`, `AZ` sont donnés). Le couple est pris au centre de cisaillement
  (MT_S = MT − EZ·VY + EY·VZ, avec les `EY`, `EZ` d'`AFFE_CARA_ELEM`).
- **Section variable** : `VARI_SECT='AFFINE'` (section `RECTANGLE`) et
  `VARI_SECT='HOMOTHETIQUE'` (sections `GENERALE`, `RECTANGLE`, `CERCLE`) ; la section est
  évaluée à chaque point de quadrature, selon les lois de la géométrie (rectangle : A et
  IY linéaires ou cubiques selon la dimension qui varie, J par la formule de Roark ;
  homothétique : A en puissance 2, inerties en puissance 4).
- **Charges réparties** (`FORCE_POUTRE` constante ou fonction de X, Y, Z, `INST`, en
  composantes globales FX, FY, FZ ou locales N, VY, VZ, moments MX, MY, MZ ; pesanteur) :
  le vecteur nodal est le travail exact de la charge dans les déplacements de la solution
  exacte ; les fonctions sont évaluées à chaque point de quadrature.
- **Déformations imposées** (`PRE_EPSI` EPX, KY, KZ, constantes ou fonctions de X, Y, Z,
  `INST`) et **dilatation thermique** (`AFFE_VARC` TEMP, `VALE_REF`) : par le travail
  virtuel des déformations imposées le long de l'arc.
- **Masse** (`MASS_MECA`) : masse cohérente construite avec les fonctions de forme
  statiques exactes de l'élément, inertie de rotation de la section comprise ;
  `MASS_MECA_DIAG` en donne la version diagonale.
- **Efforts** (`EFGE_ELNO`, `SIEF_ELGA`) : S(s) aux nœuds et aux points de Gauss, valeurs
  de la solution exacte entre les nœuds ; `DEGE_ELNO` : C(s) S(s).

## Données

```python
MO = AFFE_MODELE(MAILLAGE=MA, AFFE=_F(GROUP_MA="ARC", PHENOMENE="MECANIQUE",
                                      MODELISATION="POU_COURBE"))
CARA = AFFE_CARA_ELEM(MODELE=MO, POUTRE=_F(
    GROUP_MA="ARC", SECTION="GENERALE",
    CARA=("A", "IY", "IZ", "AY", "AZ", "JX", "EY", "EZ"),
    VALE=(0.01, 2e-5, 1e-5, 1.2, 1.5, 3e-5, 0.05, -0.03)))
```

Le maillage est en `SEG3` ; un arc est découpé en éléments dont chaque nœud milieu est sur
le cercle. Toutes les commandes de code_aster qui acceptent une poutre (`MECA_STATIQUE`,
`STAT_NON_LINE`, `CALC_MODES`, `DYNA_VIBRA`, `CALC_CHAMP`, `POST_ELEM` / `MASS_INER`)
acceptent l'élément.

## Efforts et déplacements en travée (`POST_BARRE`)

`POST_BARRE` donne les efforts et les déplacements exacts en tout point de l'arc, charges
du calcul comprises (`FORCE_POUTRE`, `PESANTEUR`, `PRE_EPSI`, dilatation), sans la
restriction de `CALC_CHAMP` à une seule charge répartie (voir `charges_barres.md`).

## Charges en travée (`CALC_CHAR_BARRE`)

`CALC_CHAR_BARRE` découpe les charges ponctuelles et réparties le long d'un chemin qui
traverse des arcs (abscisse en longueur d'arc) ou dans chaque maille d'un groupe ; les
morceaux gardent leur repère (global, local de l'arc en chaque point, projeté) et les
forces nodales équivalentes sont celles de l'élément. Appliquées par `AFFE_CHAR_BARRE`,
elles donnent les déplacements nodaux exacts, et `POST_BARRE` (`CHARGE_BARRE`) les
efforts et déplacements exacts en travée (voir `charges_barres.md`).

## Précontrainte par câbles adhérents

`DEFI_CABLE_BP` accepte un béton représenté par des poutres `POU_COURBE` : chaque nœud
du câble est rattaché par un bras rigide au point le plus proche de l'arc, dont le
déplacement et la rotation sont ceux des fonctions de forme statiques exactes de
l'élément. Les efforts nodaux équivalents à l'effort du câble sont alors exacts quelle
que soit la position des nœuds du câble le long de l'arc (voir
`cable_bp_poutres.md`).

## Précontrainte par charges équivalentes

`CALC_PRECONT_BARRE`, `DEFI_MAILLAGE_CABLE` et `CALC_PERTES_PRECONT` acceptent des
chemins qui traversent des arcs `POU_COURBE` : les excentricités sont mesurées dans les
axes locaux de l'arc au point, l'angle de frottement est celui de la tangente du câble,
et les pertes utilisent la section à l'abscisse du câble (voir `precontrainte.md`).

## Options

`RIGI_MECA`, `RIGI_MECA_TANG`, `FULL_MECA`, `RAPH_MECA` (`RELATION='ELAS'`,
`DEFORMATION='PETIT'`), `FORC_NODA`, `MASS_MECA`, `MASS_MECA_DIAG`, `MASS_MECA_EXPLI`,
`M_GAMMA`, `AMOR_MECA`, `MASS_INER`, `CHAR_MECA_FR1D1D`, `CHAR_MECA_FF1D1D`,
`CHAR_MECA_PESA_R`, `CHAR_MECA_EPSI_R`, `CHAR_MECA_EPSI_F`, `CHAR_MECA_TEMP_R`,
`SIEF_ELGA`, `EFGE_ELNO`, `DEGE_ELNO`, `REPERE_LOCAL`. Les autres options (rigidité
géométrique, contraintes `SIPO_ELNO`, charges complexes) ne sont pas déclarées : l'élément
s'arrête en erreur plutôt que de donner un résultat approché.

## Limites

- Élastique linéaire en petites déformations (message `POUTRECOURBE_5` sinon).
- `FORCE_POUTRE` avec `TYPE_CHARGE='VENT'` est refusé (`POUTRECOURBE_6`) : donner la force
  par unité de longueur.
- `PRE_EPSI` avec `VECT_2` est refusé (`POUTRECOURBE_4`) : les courbures sont données dans
  le repère local, qui suit l'arc.
- Comme pour toutes les poutres de code_aster, `CALC_CHAMP` ne transmet aux options
  `EFGE_ELNO` et `SIEF_ELGA` qu'une seule charge répartie et jamais `PRE_EPSI` : avec
  plusieurs charges réparties ou une déformation imposée, utiliser `POST_BARRE`, qui les
  relit toutes dans le résultat.
