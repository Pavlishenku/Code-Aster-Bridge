# Module équivalent d'Ernst des haubans

Un hauban modélisé par une seule barre droite ignore la flèche due à son
poids propre : sa raideur de corde est surestimée. La correction classique
d'Ernst remplace le module E par un module équivalent qui ajoute à
l'allongement élastique celui de la flèche. Deux commandes la mettent en
œuvre :

1. `CALC_MODULE_ERNST` (opérateur Fortran `op0013`) : module tangent, et
   sécant si un second état est donné, de chaque maille d'un groupe, dans
   l'état de tension d'un résultat ; table.
2. `AFFE_MATERIAU_ERNST` : macro-commande qui produit le champ de matériaux
   avec ces modules sur les haubans, les autres matériaux étant affectés
   comme dans `AFFE_MATERIAU`.

## Formules

Pour une maille de corde Lc, de projection horizontale l (perpendiculaire à
la pesanteur), de section A, de poids w = ρ A g par unité de longueur et de
tension T (contrainte σ = T / A, poids volumique γ = ρ g) :

- module tangent : E_t = E / (1 + (γ l)² E / (12 σ³)) ;
- module sécant entre les états σ1 et σ2 :
  E_s = E / (1 + (γ l)² (σ1 + σ2) E / (24 σ1² σ2²)), avec l pris dans le
  premier état ;
- paramètre de flèche : χ = w l / T.

E_t A / Lc est la raideur de la barre élastique en série avec le ressort de
flèche de la chaînette parabolique : Lc / (E_t A) = Lc / (E A) +
(w l)² Lc / (12 T³).

## Utilisation

```python
TAB = CALC_MODULE_ERNST(
    RESULTAT=RESU,            # evol_elas, evol_noli ou mult_elas
    CARA_ELEM=CARA,
    CHAM_MATER=CHMAT,
    GROUP_MA="HAUBANS",       # une maille par hauban
    NUME_ORDRE=1,             # défaut : dernier numéro d'ordre
    NUME_ORDRE_FIN=2,         # facultatif : module sécant
    PESANTEUR=_F(GRAVITE=9.81, DIRECTION=(0.0, 0.0, -1.0)),
    GEOMETRIE="DEFORMEE",     # ou "INITIALE"
    CHI_MAXI=0.1,             # alarme au-delà
)
CHE = AFFE_MATERIAU_ERNST(
    MAILLAGE=MA,
    AFFE=_F(TOUT="OUI", MATER=ACIER),
    TABLE=TAB,
    MODULE="TANGENT",         # ou "SECANT"
)
```

Table : `NUME_MAILLE`, `L_CORDE`, `L_HORIZ`, `TENSION`, `CHI`, `E`, `NU`,
`RHO`, `ALPHA`, `E_TANG`, et avec `NUME_ORDRE_FIN` : `NUME_ORDRE`,
`TENSION_FIN`, `E_SECANT`.

- **Éléments** : `BARRE`, `2D_BARRE` et `CABLE`. Pour une barre, T est
  l'effort normal N de `SIEF_ELGA`. Pour un câble, N est conjugué de la
  déformation de Green rapportée à la longueur du maillage Lm ; la tension
  vraie est T = N Lc / Lm.
- **Géométrie** : la corde est prise sur la géométrie déformée (maillage
  plus `DEPL`) ou initiale.
- **Matériau** : `ELAS` avec `RHO` obligatoire. Chaque hauban reçoit une
  copie de son matériau d'origine (dernière occurrence d'`AFFE` qui le
  couvre) où seul le module d'Young de `ELAS` est remplacé par E_t ou E_s :
  les autres paramètres élastiques (ν, ρ, α, amortissements) et les autres
  comportements (`CABLE`, `ECRO_LINE`…) sont conservés. Un matériau à
  élasticité fonction (`ELAS_FO`) est refusé (`ERNST_12`), de même qu'une
  occurrence d'`AFFE` affectant plusieurs matériaux à un hauban
  (`ERNST_11`).
- **Maillage** : `AFFE_MATERIAU_ERNST` ajoute au maillage un groupe d'une
  maille `_ERNST_nnnnnn` par hauban.

## Précision

- L'écart du module d'Ernst à la raideur de corde exacte de la chaînette
  élastique (Irvine) est d'environ χ² / 5 sur le terme de flèche. Au-delà
  de `CHI_MAXI` (0,1 par défaut, soit un écart de l'ordre de 2e-3), une
  alarme invite à mailler la chaînette en éléments `CABLE`.
- La formule classique prend le terme élastique sur la longueur de corde et
  non sur la longueur à vide ; l'écart correspondant est de l'ordre de σ / E
  (environ 1e-3 pour un acier à 300 MPa).
- Le module sécant suppose la projection horizontale l constante entre les
  deux états.
