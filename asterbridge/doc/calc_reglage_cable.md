# CALC_REGLAGE_CABLE

Macro-commande (Python) de réglage de câbles, suspentes ou haubans par
raccourcissements imposés. Elle enchaîne les calculs que demande
`CALC_REGLAGE` : état de base, cas unitaires, résolution, état réglé ; en
non linéaire, elle itère jusqu'à stabilisation.

## Principe

Chaque inconnue est le raccourcissement x (déformation, positif quand
l'élément raccourcit) imposé uniformément à un groupe de mailles. Il est
imposé par une variation de température ΔT = −x / ALPHA limitée au groupe,
car code_aster retranche la déformation thermique des efforts dans les
éléments, ce qu'il ne fait pas pour un chargement `PRE_EPSI`. Les cibles en
effort (`SIEF_ELGA` d'une suspente) sont ainsi justes.

- **Linéaire** (`TYPE_CALCUL='LINEAIRE'`, `MECA_STATIQUE`) : un calcul de
  base, un calcul par inconnue avec x = 1, la colonne étant la différence avec
  la base ; une résolution par `CALC_REGLAGE`.
- **Longueur à vide** (`VARIABLE='LONGUEUR_VIDE'`, non linéaire, éléments
  `CABLE`) : x est le raccourcissement relatif de la longueur à vide,
  l0* = (1 − x) l0, imposé exactement par la variable de commande `EPSA`
  (`EPSAXX` = −x, voir `longueur_vide_cable.md`), de 0 à l'instant 0 à sa
  valeur à l'instant 1. Le matériau n'a pas besoin d'`ALPHA`, et la loi est
  celle du câble de longueur à vide l0*, sans l'écart de l'ordre de x de
  l'approche thermique.
- **Non linéaire** (`'NON_LINEAIRE'`, `STAT_NON_LINE`) : méthode de Newton.
  À l'itéré x_k, les colonnes sont les quotients
  (R(x_k + PAS e_i) − R(x_k)) / PAS, l'incrément dx est donné par
  `CALC_REGLAGE`, et x_{k+1} = x_k + dx jusqu'à
  max|dx| ≤ `RESI_RELA` · max|x_{k+1}|. Chaque itération coûte un calcul
  plus un par inconnue. La température croît linéairement de l'instant 0 à
  l'instant 1, puis reste constante : la liste d'instants va de 0 à 1.

## Syntaxe

```python
TAB = CALC_REGLAGE_CABLE(
    MODELE=MO, CHAM_MATER=CHMAT, CARA_ELEM=CARA,
    EXCIT=(_F(CHARGE=APPUIS), _F(CHARGE=POIDS, FONC_MULT=RAMPE)),
    TYPE_CALCUL="NON_LINEAIRE",
    COMPORTEMENT=_F(RELATION="CABLE", DEFORMATION="GROT_GDEP"),
    INCREMENT=_F(LIST_INST=TEMPS),          # de 0 à 1
    NEWTON=_F(MATRICE="TANGENTE"),
    CONVERGENCE=_F(RESI_GLOB_RELA=1.0e-10),
    VARIABLE="LONGUEUR_VIDE",               # ou "TEMP" (défaut)
    PAS=1.0e-4, ITER_MAXI=10, RESI_RELA=1.0e-6,
    INCONNUE=(_F(GROUP_MA="S1", NOM="S1", VALE_MIN=-0.01),
              _F(GROUP_MA="S2", NOM="S2", COUT=0.0)),
    CIBLE=(
        _F(GROUP_NO="P1", NOM_CMP="DZ", VALE=0.0),
        _F(GROUP_MA="E2", NOM_CHAM="SIEF_ELGA", NOM_CMP="N", VALE=3.0e5),
    ),
    RESULTAT=CO("REGLE"),                   # état réglé (facultatif)
)
```

- `CIBLE` : mêmes mots-clés que `CALC_REGLAGE` (cibles nodales ou dans un
  élément, égalités, moindres carrés ou inégalités `INFERIEUR` /
  `SUPERIEUR`). `REAC_NODA`, `FORC_NODA`,
  `SIEF_ELNO` et `EFGE_ELNO` sont calculés par la macro-commande.
- `INCONNUE` : `GROUP_MA` (un ou plusieurs groupes, un seul matériau),
  `NOM`, `COUT`, bornes `VALE_MIN` et `VALE_MAX` du raccourcissement. En non
  linéaire, les bornes sont transmises à `CALC_REGLAGE` comme bornes de
  l'incrément (borne moins itéré courant).
- `RESULTAT` : état réglé, `evol_elas` en linéaire, `evol_noli` en non
  linéaire.

## Table produite

- `ENTITE='INCONNUE'` : `NOM`, `RACCOURCISSEMENT` (x), `DELTA_TEMP`
  (−x / ALPHA, la variation de température équivalente) ou, avec
  `VARIABLE='LONGUEUR_VIDE'`, `EPSAXX` (−x, la valeur de la variable de
  commande).
- `ENTITE='CIBLE'` : `NOM`, `VALE_CIBLE`, `VALE_ATTEINTE` (prédiction de la
  dernière résolution, exacte en linéaire, au second ordre en dx près en
  non linéaire ; l'état réglé `RESULTAT` donne la valeur calculée).
- `NB_ITER` : nombre d'itérations.

Un raccourcissement négatif est un allongement.

## Conditions d'emploi

- Avec `VARIABLE='TEMP'`, le matériau des groupes réglés porte un `ALPHA`
  non nul dans `ELAS`. Avec `'LONGUEUR_VIDE'`, les groupes réglés sont des
  éléments `CABLE` (les autres éléments ne lisent pas `EPSA`).
- Le champ de matériau ne porte pas de variable de commande (la
  macro-commande ajoute la température).
- Élément `CABLE` : l'effort `N` de `SIEF_ELGA` vaut EA (g − ε_th), g étant
  la déformation de Green rapportée à la longueur du maillage l0. C'est
  l'effort conjugué de g, et non la tension vraie, qui vaut T = N l / l0.
  Viser une tension vraie demande cette correction (faible si le maillage est
  proche de la géométrie réglée).
