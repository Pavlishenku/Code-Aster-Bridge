# Longueur à vide des éléments CABLE

La longueur à vide (longueur sans tension) d'un élément `CABLE` peut être
donnée indépendamment de la géométrie du maillage, et modifiée d'un instant à
l'autre d'un calcul `STAT_NON_LINE`. C'est le moyen de modéliser un câble
réglé (longueurs à vide issues de `CALC_FORME_CABLE`), un raccourcissement de
suspente ou de hauban au vérin, ou un phasage de montage.

## Principe

La variable de commande `EPSA` (composante `EPSAXX`, champ `EPXX`) donne le
rapport des longueurs :

    l0* = λ l0,   λ = 1 + EPSAXX,

l0 étant la longueur de l'élément dans le maillage. L'élément `CABLE`
(`GROT_GDEP`) a pour énergie E A l0* (g* − ε_th)² / 2, avec la déformation de
Green sur la longueur à vide g* = (l² − l0*²) / (2 l0*²). L'effort conjugué de
la déformation de Green sur la longueur du maillage, que l'élément calcule et
range dans `SIEF_ELGA`, est exactement

    N = E A / λ³ (g − (λ² − 1) / 2 − λ² ε_th),

de module tangent E A / λ³ ; la tension vraie vaut T = N l / l0. Sans `EPSA`,
λ = 1 et l'élément est inchangé.

Ce n'est pas une déformation imposée linéarisée : la loi est celle d'un câble
dont la longueur sans tension est l0*, quelle que soit la géométrie du
maillage. Imposer un raccourcissement par une variation de température
(ε_th = −x) revient à remplacer (λ² − 1) / 2 par λ − 1 et à garder le module
E A : l'écart est de l'ordre de x sur la tension.

## Syntaxe

Longueurs à vide constantes (carte) :

```python
EPC = CREA_CHAMP(
    TYPE_CHAM="CART_EPSI_R", OPERATION="AFFE", MAILLAGE=MA,
    AFFE=(_F(GROUP_MA="SUSP1", NOM_CMP=("EPXX", "EPYY", "EPZZ", "EPXY", "EPXZ", "EPYZ"),
             VALE=(l0s_1 / lmail_1 - 1.0, 0.0, 0.0, 0.0, 0.0, 0.0)),
          ...),
)
CHMAT = AFFE_MATERIAU(MAILLAGE=MA, AFFE=_F(TOUT="OUI", MATER=MAT),
                      AFFE_VARC=_F(TOUT="OUI", CHAM_GD=EPC, NOM_VARC="EPSA"))
```

Longueurs à vide modifiées au cours du calcul (interpolées linéairement entre
les instants) :

```python
EP1 = CREA_CHAMP(TYPE_CHAM="ELNO_EPSI_R", OPERATION="AFFE", MODELE=MO, AFFE=...)
EP2 = CREA_CHAMP(TYPE_CHAM="ELNO_EPSI_R", OPERATION="AFFE", MODELE=MO, AFFE=...)
EVA = CREA_RESU(OPERATION="AFFE", TYPE_RESU="EVOL_VARC", AFFE=(
    _F(NOM_CHAM="EPSA_ELNO", CHAM_GD=EP1, INST=0.0),
    _F(NOM_CHAM="EPSA_ELNO", CHAM_GD=EP1, INST=1.0),
    _F(NOM_CHAM="EPSA_ELNO", CHAM_GD=EP2, INST=2.0),     # raccourcissement entre 1 et 2
))
CHMAT = AFFE_MATERIAU(MAILLAGE=MA, AFFE=_F(TOUT="OUI", MATER=MAT),
                      AFFE_VARC=_F(TOUT="OUI", EVOL=EVA, NOM_VARC="EPSA",
                                   NOM_CHAM="EPSA_ELNO"))
```

Seule la composante `EPXX` est lue par l'élément `CABLE` ; les autres valent
zéro. Une longueur à vide nulle ou négative (`EPXX` ≤ −1) arrête le calcul
(`LONGVIDE_1`).

## Modifications de code_aster

- `te0160` (forces internes et rigidité tangente de `CABLE`) : lecture de
  `EPSAXX` et loi ci-dessus.
- Catalogue `meca_cable.py` : option `CHAR_MECA_EPSA_R` (second membre nul,
  comme `CHAR_MECA_TEMP_R` : l'effet est dans les forces internes, `te0162`)
  et champ `EPSI_R` aux nœuds de `TOU_INI_ELNO`, nécessaire à
  `CREA_CHAMP(TYPE_CHAM="ELNO_EPSI_R")`.
- `te0150` et catalogues `meca_pou_d_e.py`, `meca_pou_d_t.py`,
  `meca_pou_d_tg.py` : option `CHAR_MECA_EPSA_R` des poutres, pour un modèle
  mêlant câbles et poutres (pont suspendu et son tablier). Second membre nul
  où `EPSA` est absente ou nulle ; arrêt (`LONGVIDE_2`) où une valeur non
  nulle serait ignorée. `EPSA` s'affecte donc aux seules mailles de câbles.

## Limites

- Élément `CABLE` seulement ; les barres (`BARRE`, petites déformations
  réactualisées) ne lisent pas `EPSA`.
- La dilatation thermique reste une déformation de Green sur la longueur à
  vide (ε_th soustrait de g*), comme dans l'élément d'origine.
