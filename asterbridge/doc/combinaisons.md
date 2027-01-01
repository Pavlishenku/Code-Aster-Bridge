# Combinaisons EN 1990 et enveloppes

Deux opérateurs Fortran :

1. `CALC_COMB_EUROCODE` (`op0043`) : combinaisons d'actions de l'EN 1990
   (ELU fondamental, ELS caractéristique, fréquent et quasi-permanent) ;
   table des coefficients.
2. `CALC_ENVELOPPE` (`op0046`) : enveloppe d'un champ sur ces combinaisons,
   avec la combinaison déterminante et les composantes concomitantes.

## Combinaisons

```python
COMB = CALC_COMB_EUROCODE(
    PERMANENTE=_F(NOM_CAS=("G", "SUPERSTR"), GAMMA_SUP=1.35, GAMMA_INF=1.0),
    PRECONTRAINTE=_F(NOM_CAS="P", GAMMA=1.0, COEF_SUP=1.1, COEF_INF=0.9),
    VARIABLE=(
        _F(NOM_ACTION="TRAFIC", NOM_CAS=("TS", "UDL"), PSI0=(0.75, 0.4),
           PSI1=(0.75, 0.4), PSI2=0.0, GAMMA=1.35),
        _F(NOM_ACTION="VENT", NOM_CAS="VENT", PSI0=0.6, PSI1=0.2, PSI2=0.0),
        _F(NOM_ACTION="TEMP", NOM_CAS=("TEMP+", "TEMP-"), PSI0=0.6, PSI1=0.6, PSI2=0.5),
    ),
    INCOMPATIBILITE=_F(NOM_ACTION=("VENT", "TEMP")),
    SITUATION=("ELU_FONDAMENTAL", "ELS_CARACTERISTIQUE"),   # défaut : les quatre
    EXPRESSION="6.10",        # ou "6.10a_b" avec XI (défaut 0,85)
    FORMAT="INTERVALLE",      # ou "POST_COMBINAISON"
)
```

- **Situations** (EN 1990, 6.4.3.2 et 6.5.3) :
  - ELU fondamental (6.10) : Σ γ_G G + γ_P P + γ_Q,1 Q_1 + Σ γ_Q,i ψ_0,i Q_i ;
    avec `6.10a_b`, la paire 6.10a (toutes les actions variables à γ ψ_0,
    sans action dominante) et 6.10b (γ_G,sup réduit par ξ) ;
  - ELS caractéristique : G + P + Q_1 + Σ ψ_0,i Q_i ;
  - ELS fréquent : G + P + ψ_1,1 Q_1 + Σ ψ_2,i Q_i ;
  - ELS quasi-permanent : G + P + Σ ψ_2,i Q_i ;
  - ELU d'équilibre statique `ELU_EQU` (jeu A, tableau A2.4(A)) : expression
    6.10 avec `GAMMA_SUP_EQU` / `GAMMA_INF_EQU` des actions permanentes
    (défaut 1,05 / 0,95, annexe nationale) et `GAMMA_EQU` des actions
    variables (défaut 1,5 ; 1,35 pour le trafic routier à donner) ;
  - ELU géotechnique `ELU_GEO` (jeu C, tableau A2.4(C)) : `GAMMA_SUP_GEO` /
    `GAMMA_INF_GEO` (défaut 1,0) et `GAMMA_GEO` (défaut 1,3 ; 1,15 pour le
    trafic routier selon l'annexe nationale) ;
  - ELU accidentel `ELU_ACCIDENTEL` (6.11b) : G + P + A_d + (ψ_1,1 ou ψ_2,1)
    Q_1 + Σ ψ_2,i Q_i, une série de combinaisons par occurrence
    d'`ACCIDENTELLE`, dont les cas valent 1 ; `PSI_DOMINANTE` choisit ψ_1
    (action variable dominante, une combinaison par action) ou ψ_2 (toutes les
    actions variables à ψ_2, sans dominante ; c'est le choix du guide Sétra
    pour le choc d'un véhicule sur une pile, avec 0,5 Tk à donner en ψ_2) ;
  - ELU sismique `ELU_SISMIQUE` (6.12b) : G + P + A_Ed + Σ ψ_2,i Q_i, une
    série par occurrence de `SISMIQUE` ; `PSI2_SISMIQUE` d'une action variable
    remplace son ψ_2 dans cette seule situation (trafic routier : 0,2 selon
    l'EN 1998-2 4.1.2 et son annexe nationale).

  Dans les situations accidentelle et sismique, la précontrainte vaut 1 (P0
  de la fourchette BPEL vaut 0) et les actions permanentes 1. Les autres cas
  accidentels ou sismiques valent 0. Les situations EQU, GEO, accidentelle et
  sismique ne sont pas produites par défaut.
- **Actions variables** : chacune est tour à tour dominante. Une action peut
  regrouper plusieurs cas (par exemple TS et UDL du groupe gr1a), avec un ψ
  par cas ou un ψ commun.
- **Incompatibilités** : les actions citées ensemble sous `INCOMPATIBILITE`
  ne se combinent jamais (par exemple vent et température, EN 1990 A2.2.2
  (6) ; neige et trafic, A2.2.2 (4)). Les actions d'accompagnement d'une
  action dominante sont successivement chaque ensemble maximal d'actions
  compatibles entre elles et avec elle ; une combinaison par ensemble,
  suffixée `_1`, `_2`…
- **Noms** : `ELU_<action>`, `ELUA`, `ELUB_<action>`, `CAR_<action>`,
  `FRE_<action>`, `QP`, `EQU_<action>`, `GEO_<action>`,
  `ACC<i>_<action>` (ψ_1 dominant) ou `ACC<i>` (ψ_2), `SIS<i>` ; un nom d'action compte au plus 10 caractères.
  Deux combinaisons identiques d'une même situation n'en font qu'une.

### Valeurs caractéristiques de la précontrainte

`FOURCHETTE` règle les coefficients ELS d'une occurrence de `PRECONTRAINTE`
à la place de `COEF_SUP` et `COEF_INF` :

| `FOURCHETTE` | Cas | ELS (sup / inf) | ELU |
| --- | --- | --- | --- |
| `EC2_POST_TENSION` | Pm,t | r_sup = 1,10 ; r_inf = 0,90 | γ_P |
| `EC2_PRETENSION` | Pm,t | r_sup = 1,05 ; r_inf = 0,95 (aussi pour la précontrainte extérieure) | γ_P |
| `BPEL` | (P0, Pm) | P1 = 1,02 P0 − 0,80 ΔP ; P2 = 0,98 P0 − 1,20 ΔP | γ_P Pm |

Valeurs de l'EN 1992-1-1, 5.10.9, reprises par le guide Sétra « Eurocode 2 –
Application aux ponts-routes en béton » (2008) : 10 % pour la précontrainte
intérieure adhérente par post-tension, 5 % pour la pré-tension et la
précontrainte extérieure. Pour le BPEL, `NOM_CAS` donne deux cas : l'effet de
la précontrainte initiale P0 (fin de mise en tension) et celui de la
précontrainte probable Pm = P0 − ΔP à l'instant considéré. Avec
ΔP = P0 − Pm, P1 = 0,22 P0 + 0,80 Pm et P2 = −0,22 P0 + 1,20 Pm : ce sont les
coefficients des deux cas ; à l'ELU, Pm seul (P0 à 0).

L'effet d'un cas de précontrainte s'obtient par différence de deux calculs
(`RESULTAT_REFE` de `CALC_ENVELOPPE`, ci-dessous) : calcul avec
précontrainte moins calcul sans précontrainte, aux mêmes instants. La
différence est exacte quand le comportement est linéaire en contrainte
(élasticité, fluage `BETON_FLUA_VIEIL`) ; avec une relaxation non linéaire,
elle donne l'effet de la précontrainte dans l'état réel de la structure.

### Format `INTERVALLE`

Une ligne par combinaison et par cas : `NOM_COMB`, `SITUATION`, `NOM_CAS`,
`COEF_MINI`, `COEF_MAXI`. Une action permanente reçoit [γ_inf, γ_sup] à l'ELU
et [1, 1] à l'ELS ; la précontrainte [γ_P, γ_P] à l'ELU et
[`COEF_INF`, `COEF_SUP`] à l'ELS ; une action variable [0, γ ψ] : elle n'agit
que là où elle est défavorable. Les cas variables de coefficient nul ne sont
pas listés. C'est l'entrée de `CALC_ENVELOPPE`.

Plusieurs cas de précontrainte prennent ensemble leur valeur supérieure ou
inférieure : une combinaison qui en compte au moins deux à coefficients
distincts est dédoublée en `<nom>/P+` et `<nom>/P-`, les cas de précontrainte
y ayant un coefficient fixe. Un cas seul garde son intervalle, ce qui revient
au même pour un effet linéaire.

### Format `POST_COMBINAISON`

Coefficients explicites pour `POST_COMBINAISON` (`TABLE_COEF`) : une colonne
`NOM_COMB` puis une colonne par cas. Chaque combinaison donne une ligne avec
les actions permanentes toutes à leur valeur supérieure (`/G+`) et une avec
toutes à leur valeur inférieure (`/G-`), de même pour la précontrainte à
l'ELS (`/P+`, `/P-`). Les actions variables y sont à leur pleine valeur :
c'est la liste classique des combinaisons, plus courte mais moins sévère que
l'enveloppe, qui choisit chaque coefficient point par point.

## Enveloppe

```python
ENV = CALC_ENVELOPPE(
    TABLE_COMB=COMB,
    SITUATION="ELU_FONDAMENTAL",      # facultatif : filtre de la table
    AFFE=(
        _F(NOM_CAS="G", RESULTAT=RESU_G),
        _F(NOM_CAS="TS", RESULTAT=RESU_TS, NUME_ORDRE=1),   # ou INST
        ...
    ),
    NOM_CHAM="EFGE_ELNO",             # tout champ aux noeuds ou par éléments
    NOM_CMP=("MFY", "MFZ"),           # défaut : toutes les composantes
    GROUP_MA="TABLIER",               # GROUP_NO pour un champ aux noeuds
)
```

En chaque point (noeud, ou maille, point et sous-point) et pour chaque
composante, la combinaison k vaut au maximum
Σ_j max(a_kj,min v_j, a_kj,max v_j), et au minimum la somme des minima : chaque
coefficient prend, indépendamment, la valeur la plus défavorable de son
intervalle. L'enveloppe est l'extrême sur les combinaisons.

`RESULTAT_REFE` (avec `NUME_ORDRE_REFE` ou `INST_REFE`, par défaut le
dernier numéro d'ordre) soustrait au champ du cas celui d'un autre résultat,
de même modèle et de mêmes composantes :

```python
AFFE=(
    _F(NOM_CAS="G", RESULTAT=SANS, INST=TF),
    _F(NOM_CAS="P0", RESULTAT=TOT, INST=T0, RESULTAT_REFE=SANS, INST_REFE=T0),
    _F(NOM_CAS="PT", RESULTAT=TOT, INST=TF, RESULTAT_REFE=SANS, INST_REFE=TF),
)
```

Table : `NUME_NOEUD` ou `NUME_MAILLE`, `POINT`, `SOUS_POINT` ; `NOM_CMP`,
`EXTREMUM` (`MAX` ou `MIN`), `VALE`, `NOM_COMB` (combinaison déterminante),
puis une colonne par composante du champ : les valeurs **concomitantes**,
c'est-à-dire la même combinaison des mêmes cas avec les mêmes coefficients.
L'état donné avec un extrême est donc un état cohérent, utilisable pour
une vérification de section (moment et effort normal concomitants).

### Enveloppe aux stations des barres

Les cas peuvent être des tables, par exemple les stations de `POST_BARRE` :
chaque ligne est un point, `NOM_PARA` désigne les colonnes réelles prises
comme composantes et `PARA_CLE` les colonnes qui identifient les lignes
(recopiées dans la table produite, et vérifiées identiques d'un cas à
l'autre). `NUME_ORDRE` sous `AFFE` retient les lignes de ce numéro d'ordre.

```python
ENV = CALC_ENVELOPPE(
    TABLE_COMB=COMB,
    AFFE=(_F(NOM_CAS="G", TABLE=STA_G), _F(NOM_CAS="TS", TABLE=STA_TS), ...),
    NOM_PARA=("N", "VY", "VZ", "MT", "MFY", "MFZ"),
    NOM_CMP="MFY",
    PARA_CLE=("NUME_MAILLE", "ABSC"),
)
```

Les charges réparties doivent alors être données par `CALC_CHAR_BARRE`
(et `CHARGE_BARRE` de `POST_BARRE`), qui porte la solution en travée.

## Limites

- Champs réels ; les cas manquants en un point valent zéro.
- Une action permanente est entièrement à γ_sup ou à γ_inf en un point donné
  (pas de répartition favorable / défavorable à l'intérieur d'une action) :
  pour séparer des parties, en faire des cas distincts.
- Les actions sismiques sont combinées comme des cas de charge : la
  combinaison des directions (règle 30 %, EN 1998-1 4.3.3.5.2) et les
  réponses spectrales sont à former en amont (par exemple `COMB_MODE` et
  `COMB_DIRECTION` de `COMB_SISM_MODAL`), chaque cas d'une occurrence de
  `SISMIQUE` valant 1.
- La variante EQU avec vérification de la résistance structurale (tableau
  A2.4(A), note 2 : 1,35 / 1,25) et la construction en encorbellement
  (1,02 / 0,98) s'obtiennent en donnant les coefficients `GAMMA_*_EQU`.
