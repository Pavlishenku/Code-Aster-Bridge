# Modélisation `POU_D_TGV` : poutre à torsion gênée exacte (Vlasov)

`POU_D_TGV` (élément `MECA_POU_D_TGV`) est la poutre droite à 7 degrés de liberté par
nœud de `POU_D_TG` (DX, DY, DZ, DRX, DRY, DRZ, GRX), dont la partie torsion-gauchissement
est la solution exacte de l'équation de Vlasov :

    EIw θ'''' − GJ θ'' = m(x)

où θ est la rotation de torsion (DRX), θ' le taux de torsion (GRX), GJ = G·JX et
EIw = E·JG. Un seul élément donne la solution nodale exacte, quelle que soit sa longueur,
alors que l'interpolation cubique de `POU_D_TG` demande un maillage fin dès que
μ = L·√(GJ/EIw) dépasse l'unité (sections ouvertes de grande longueur, caissons).

La traction, la flexion (Timoshenko si `AY`, `AZ` sont donnés), la masse et le passage au
centre de cisaillement (`EY`, `EZ`) sont ceux de `POU_D_TG`.

## Ce que l'élément calcule exactement

- **Rigidité** (`RIGI_MECA`) : bloc torsion-gauchissement de la solution homogène, avec
  t = tanh(μ/2) :
  K(θ1,θ1) = EIw/L³ · μ³/(μ − 2t), K(θ1,θ'1) = EIw/L² · μ²t/(μ − 2t), et les termes
  K(θ'1,θ'1), K(θ'1,θ'2) correspondants. Pour μ < 1, les mêmes fonctions sont évaluées
  par leur série en μ² (coefficients rationnels exacts jusqu'à μ¹⁶) ; elles tendent vers
  la matrice cubique de `POU_D_TG` quand μ → 0.
- **Charges réparties** (`FORCE_POUTRE`, pesanteur, vent) : le couple réparti linéaire
  autour du centre de cisaillement, m_S = MT + EY·q_z − EZ·q_y, donne les couples et
  bimoments nodaux équivalents exacts (intégrale des fonctions de forme exactes). La
  partie flexion reste celle de `POU_D_TG`.
- **Efforts aux nœuds** (`EFGE_ELNO`) : K·u − charges équivalentes ; `MT` est le couple
  total GJθ' − EIw θ''' et `BX` le bimoment EIw θ''.
- **Efforts aux points de Gauss** (`SIEF_ELGA`) : `MT` est le couple de Saint-Venant
  GJθ' et `BX` le bimoment, valeurs de la solution exacte entre les nœuds (sans la part
  d'un couple réparti dans l'élément, comme `POU_D_TG`).
- **Forces nodales** (`FORC_NODA`, `REAC_NODA`) : K·u, dilatation thermique déduite ;
  en grands déplacements, forces de l'état (voir ci-dessous).

## Calculs non linéaires

`STAT_NON_LINE` accepte `POU_D_TGV` avec `RELATION='ELAS'` et `DEFORMATION='PETIT'`
ou `'GROT_GDEP'` (`DYNA_NON_LINE` appelle les mêmes options ; il n'est pas vérifié). La flexion, l'effort normal, le repère
corotationnel et la rigidité géométrique sont ceux de `POU_D_TG` ; seul le bloc
torsion-gauchissement change :

- à chaque pas, l'état de torsion du début du pas est reconstruit à partir du couple de
  Saint-Venant et du bimoment stockés aux trois points de Gauss (`SIEF_ELGA`). La solution
  sans couple réparti a trois modes : les parties paire et impaire de θ'' aux points
  extrêmes donnent les deux modes de gauchissement, θ' au point central la torsion
  relative ;
- l'incrément de rotation et de taux de torsion du pas s'y ajoute ; les forces nodales,
  les efforts aux points de Gauss et le bloc de la matrice tangente sont ceux de la
  solution exacte ;
- `FORC_NODA`, `REAC_NODA` (en `GROT_GDEP`) et `EFGE_ELNO` reprennent la même
  reconstruction à partir de `SIEF_ELGA`.

La reconstruction suppose un état sans couple réparti dans l'élément, ce que produit le
calcul non linéaire (les charges réparties sont des forces extérieures). Un état initial
(`ETAT_INIT`) issu d'un calcul linéaire chargé par un couple réparti n'est pas de ce
type : la part répartie de son `SIEF_ELGA` serait projetée sur les trois modes.

**Pas de rotation.** En `GROT_GDEP`, la cinématique de `POU_D_TG` (et de `POU_D_T`)
cumule des incréments de déformation calculés dans le repère de fin de pas. Une rotation
rigide d'ensemble n'est pas exactement sans déformation : une console tournée de π/2 en
10 pas perd 11 % de sa longueur projetée (1,5 % en 80 pas), avec `POU_D_TG` comme avec
`POU_D_TGV`. L'erreur décroît comme la taille du pas de rotation : il faut des pas de
rotation petits (quelques centièmes de radian) quand les rotations d'ensemble sont
grandes. Les rotations propres d'un tablier de pont restent loin de ce domaine.

## Options refusées

Rigidité géométrique de flambement (`RIGI_GEOM`), efforts `SIEF_ELNO`, `SIPO_ELNO`, `SIPM_ELNO`, déformations `DEGE_ELNO`,
charges complexes, couplage fluide-structure et rotors : l'élément s'arrête en erreur
plutôt que de donner un résultat approché. Utiliser `EFGE_ELNO` pour les efforts aux
nœuds.

## Données

```python
MO = AFFE_MODELE(MAILLAGE=MA, AFFE=_F(GROUP_MA="TABLIER", PHENOMENE="MECANIQUE",
                                      MODELISATION="POU_D_TGV"))
CARA = AFFE_CARA_ELEM(MODELE=MO, POUTRE=_F(
    GROUP_MA="TABLIER", SECTION="GENERALE",
    CARA=("A", "IY", "IZ", "AY", "AZ", "EY", "EZ", "JX", "JG"),
    VALE=(A, IY, IZ, AY, AZ, EY, EZ, JX, JG)))
```

`JX` et `JG` doivent être strictement positifs (message `VLASOV_1`). Comme pour
`POU_D_TG`, `EY`, `EZ` sont les coordonnées du centre de gravité depuis le centre de
cisaillement (valeurs de `POST_ELEM`, `CARA_POUTRE`) : le centre de cisaillement est en
(−EY, −EZ) dans les axes locaux (voir `charges_barres.md`). La section est constante sur
l'élément et le degré de liberté `GRX` porte le taux de torsion θ' : on bloque le gauchissement par `GRX=0`.

## Limites

- Élastique (`RELATION='ELAS'`), section constante par élément ; en non linéaire, la
  rigidité géométrique (effet Wagner) reste celle, interpolée, de `POU_D_TG`.
- La masse (`MASS_MECA`) est celle de `POU_D_TG` (interpolation cubique de la torsion) :
  les fréquences de torsion convergent avec le maillage, elles ne sont pas exactes en un
  élément.
- `SIEF_ELGA` ignore la part d'un couple réparti entre les nœuds ; `EFGE_ELNO` en tient
  compte aux nœuds.
- `CALC_CHAMP` n'accepte qu'une charge répartie par calcul de poutres (restriction de
  code_aster pour `EFGE_ELNO`).
- `POST_BARRE` et `CALC_CHAR_BARRE` traitent `POU_D_TGV` (torsion de Vlasov en
  travée, colonnes `GRX` et `BX`, bimoments nodaux équivalents) :
  `charges_barres.md`.
