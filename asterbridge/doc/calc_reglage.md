# CALC_REGLAGE

Réglage par matrice d'influence : facteurs d'actions unitaires (précontrainte
de suspentes ou de haubans, déplacement imposé, force) qui amènent des
résultats nodaux à des valeurs cibles.

## Principe

Par superposition linéaire, chaque résultat ciblé vaut

    r_i(x) = b_i + Σ_j A_ij x_j

- `b_i` est lu dans les résultats de base (`BASE`, sommés) ;
- la colonne `j` de la matrice d'influence est lue dans le résultat de
  l'inconnue `j` (`INCONNUE`), calculé pour une action unitaire.

Les cibles sont des égalités (`TYPE='EGAL'`), des termes de moindres carrés
pondérés (`'MOINDRE_CARRE'`, `POIDS`) ou des inégalités (`'INFERIEUR'` :
r_i ≤ t_i, `'SUPERIEUR'` : r_i ≥ t_i). Une inconnue peut porter un coût
`COUT` · x_j² et des bornes `VALE_MIN` ≤ x_j ≤ `VALE_MAX`. Le problème

    min Σ_mc w_i (r_i(x) − t_i)² + Σ_j c_j x_j²
    sous r_i(x) = t_i (égalités), inégalités et bornes

est une programmation quadratique convexe.

- **Égalités seules** : système de Karush-Kuhn-Tucker, équilibré (Ruiz) puis
  factorisé par élimination de Gauss à pivot partiel.
- **Inégalités et bornes** : méthode duale d'ensemble actif de Goldfarb et
  Idnani (*Math. Programming* 27, 1983). Partant du minimum sous les
  égalités, chaque inégalité violée est ajoutée par pas complets ou partiels
  qui gardent les multiplicateurs des inégalités actives positifs ; celles
  dont le multiplicateur s'annule quittent l'ensemble actif. La méthode
  s'arrête sur un point admissible à multiplicateurs positifs : conditions de
  Karush-Kuhn-Tucker d'un problème convexe, donc minimum global. Les
  égalités restent actives ; la matrice est rendue définie positive par le
  terme ρ |E x − e|², nul sur l'ensemble admissible.
- **Contraintes incompatibles** (aucun point ne satisfait à la fois les
  égalités, les inégalités et les bornes) : erreur `REGLAGE_11`.

- Sans moindres carrés ni coût, il faut autant d'égalités que d'inconnues
  (réglage exact).
- Plus d'inconnues que d'égalités : ajouter des coûts (réglage optimisé).
- Plus de cibles que d'inconnues : moindres carrés (meilleur ajustement).
- Un système singulier (cibles dépendantes, inconnue non déterminée) est une
  erreur, jamais un choix silencieux de norme minimale. Une inégalité ne
  détermine pas une inconnue : avec des inégalités, il faut des moindres
  carrés ou des coûts qui rendent le problème strictement convexe.

## Syntaxe

```python
BASE = MECA_STATIQUE(...)                     # charges permanentes
U1 = MECA_STATIQUE(..., EXCIT=(_F(CHARGE=APPUIS),
     _F(CHARGE=AFFE_CHAR_MECA(MODELE=MO, PRE_EPSI=_F(GROUP_MA="S1", EPXX=-1.0)))))
TAB = CALC_REGLAGE(
    BASE=_F(RESULTAT=BASE, NUME_ORDRE=1),
    INCONNUE=(_F(RESULTAT=U1, NOM="S1"),
              _F(RESULTAT=U2, NOM="S2", COUT=0.0, VALE_MIN=0.0, VALE_MAX=5.0e-4)),
    CIBLE=(
        _F(GROUP_NO="P1", NOM_CHAM="DEPL", NOM_CMP="DZ", VALE=0.0),
        _F(GROUP_NO="P2", NOM_CHAM="DEPL", NOM_CMP="DZ", VALE=0.0,
           TYPE="MOINDRE_CARRE", POIDS=1.0),
        _F(GROUP_NO="A", NOM_CHAM="REAC_NODA", NOM_CMP="DZ", VALE=0.0,
           TYPE="SUPERIEUR", NOM="SOULEV"),          # pas de soulèvement
    ),
)
```

- **Cible nodale** : `GROUP_NO` (un seul noeud) avec `NOM_CHAM` = `DEPL`,
  `REAC_NODA` ou `FORC_NODA` (ces deux derniers calculés au préalable par
  `CALC_CHAMP`).
- **Cible dans un élément** : `GROUP_MA` (une seule maille) avec `NOM_CHAM` =
  `SIEF_ELGA`, `SIEF_ELNO` ou `EFGE_ELNO`, `POINT` (point de Gauss pour ELGA,
  noeud de l'élément pour ELNO) et `SOUS_POINT`. Exemples : `N` d'une
  suspente, `MFY` d'une poutre.
- **Précontrainte unitaire par `PRE_EPSI`** : composante `EPXX` pour une
  barre, `EPX` pour une poutre. Elle convient pour viser des déplacements ou
  des réactions. Avec un raccourcissement unitaire, le facteur trouvé est la
  déformation imposée.
- **Attention, cibles en effort sur un élément précontraint** : pour un
  chargement `PRE_EPSI`, code_aster calcule `SIEF_ELGA` et `EFGE_ELNO` à
  partir de la déformation totale, sans retrancher la déformation imposée ;
  l'effort relu dans l'élément précontraint est alors faux. Il faut imposer le
  raccourcissement par une température (`ALPHA` = 1 sur l'élément,
  `AFFE_VARC` limité à son groupe, ΔT = −1), que le calcul des contraintes
  retranche.

- **Colonne par différence** : `RESU_REFE` (et `NUME_ORDRE_REFE`) et `PAS`
  donnent la colonne (R − R_refe)/PAS, quotient de différences autour d'un
  état de référence. C'est la colonne tangente d'un modèle non linéaire ; la
  macro-commande `CALC_REGLAGE_CABLE` s'en sert pour sa méthode de Newton.

## Table produite

- `ENTITE='INCONNUE'` : `NOM`, `FACTEUR`, `CONTRAINTE` (`MAX` ou `MIN` si
  l'inconnue est sur sa borne active).
- `ENTITE='CIBLE'` : `NOM`, `VALE_BASE`, `VALE_CIBLE`, `VALE_ATTEINTE`
  (b_i + A_i x), `CONTRAINTE` (`ACTIVE` pour une inégalité active).

## Usage en pont suspendu ou haubané

1. Forme du câble porteur et longueurs à vide : `CALC_FORME_CABLE`.
2. Modèle complet (tablier, pylônes, suspentes), un cas de précontrainte
   unitaire par suspente ou hauban à régler.
3. `CALC_REGLAGE` sur le profil du tablier, la verticalité des pylônes ou
   des réactions.

Le réglage est linéaire. Pour un modèle non linéaire (câbles en grands
déplacements, `STAT_NON_LINE`), la macro-commande `CALC_REGLAGE_CABLE`
enchaîne les calculs et itère jusqu'à stabilisation
(`asterbridge/doc/calc_reglage_cable.md`).

## Limites

- Sans moindres carrés ni coûts, les inégalités ne suffisent pas à
  déterminer les inconnues (pas de programmation linéaire).
- Réglage linéaire. En grands déplacements, `CALC_REGLAGE_CABLE` itère
  `CALC_REGLAGE` sur `STAT_NON_LINE` et lui transmet les bornes et les
  inégalités (`VALE_MIN`, `VALE_MAX`, `TYPE_CIBLE` ; `calc_reglage_cable.md`).
