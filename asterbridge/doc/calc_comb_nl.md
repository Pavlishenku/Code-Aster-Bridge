# CALC_COMB_NL

Combinaisons d'actions calculées chacune en non linéaire, et enveloppe d'un
champ sur ces calculs, pour les structures en grands déplacements (ponts
suspendus, haubans, câbles).

## Principe

En non linéaire, la réponse à une combinaison n'est pas la combinaison des
réponses aux cas de charge : la rigidité d'un câble dépend de sa tension, donc
de toutes les charges présentes. `CALC_COMB_NL` calcule chaque combinaison par
un `STAT_NON_LINE` où les charges de chaque cas j croissent de 0 à a_kj fois
leur valeur, les charges d'`EXCIT` (appuis, déplacements imposés) gardant le
coefficient 1.

### Retrait des actions variables favorables

En non linéaire, une action variable favorable en un point ne se repère pas au
signe de sa réponse seule : son effet dépend des autres charges présentes.
Avec `CAS_VARIABLE`, chaque combinaison est aussi calculée sans chaque
sous-ensemble de ses cas variables (présents à pleine valeur ou absents,
EN 1990 6.4.3.2 (3)). Les variantes de mêmes coefficients ne sont calculées
qu'une fois ; l'enveloppe les met toutes en concurrence et désigne la variante
déterminante. Une variante est nommée par sa combinaison suivie des cas retirés
(`ELU_TRAFIC/G+/-TS-VENT`), ou par `/V` et son rang au-delà de 24 caractères.
Le nombre de variantes d'une combinaison est 2^n pour n cas variables présents,
limité à 64 (erreur `COMBNL_6`).

### Départ d'un état calculé

Avec `ETAT`, chaque combinaison repart d'un résultat `STAT_NON_LINE` (par
exemple l'état final de `CALC_PHASAGE`), contraintes et variables internes
comprises, au lieu de l'état sans contrainte. Les cas déjà présents dans cet
état (`NOM_CAS`) passent du coefficient 1 au coefficient a_kj de la
combinaison ; les autres cas croissent de 0 à a_kj. Le calcul dure `DUREE`
depuis l'instant de l'état. Les charges d'`EXCIT` gardent leur valeur dès le
début : elles doivent contenir les charges de l'état qui ne sont pas un cas de
la table (appuis finaux, superstructure).

### Coefficients

Les coefficients sont ceux de `CALC_COMB_EUROCODE` au format
`POST_COMBINAISON` : une ligne par combinaison, les actions permanentes toutes
à γ_sup (`/G+`) ou toutes à γ_inf (`/G-`), les actions variables à leur pleine
valeur. Le format `INTERVALLE`, où chaque coefficient est choisi point par
point, suppose la superposition et ne s'applique pas ici.

L'enveloppe est calculée par `CALC_ENVELOPPE` (opérateur Fortran), sur une
table où chaque combinaison est un cas unique de coefficient 1, son résultat
non linéaire : extrêmes sur les combinaisons, combinaison déterminante et
composantes concomitantes.

## Syntaxe

```python
COEF = CALC_COMB_EUROCODE(
    PERMANENTE=_F(NOM_CAS="G", GAMMA_SUP=1.35, GAMMA_INF=1.0),
    VARIABLE=(
        _F(NOM_ACTION="TRAFIC", NOM_CAS="TS", PSI0=0.4, PSI1=0.4, PSI2=0.0, GAMMA=1.35),
        _F(NOM_ACTION="VENT", NOM_CAS="VENT", PSI0=0.6, PSI1=0.2, PSI2=0.0),
    ),
    SITUATION=("ELU_FONDAMENTAL", "ELS_CARACTERISTIQUE"),
    FORMAT="POST_COMBINAISON",
)
ENV = CALC_COMB_NL(
    MODELE=MO, CHAM_MATER=CHMAT, CARA_ELEM=CARA,
    EXCIT=_F(CHARGE=BLOC),                     # coefficient 1 dans toutes les combinaisons
    TABLE_COEF=COEF,
    AFFE=(_F(NOM_CAS="G", CHARGE=CG), _F(NOM_CAS="TS", CHARGE=CQ),
          _F(NOM_CAS="VENT", CHARGE=CW)),
    COMPORTEMENT=_F(RELATION="CABLE", DEFORMATION="GROT_GDEP", TOUT="OUI"),
    CONVERGENCE=_F(RESI_GLOB_RELA=1.0e-10),    # facultatif
    NB_PAS=10,                                 # pas de chargement de chaque calcul
    NOM_CHAM="DEPL", NOM_CMP="DZ", GROUP_NO=("C6", "C14"),
    NOM_COMB=("CAR_TRAFIC", "CAR_VENT"),       # facultatif : combinaisons calculées
    CAS_VARIABLE=("TS", "VENT"),               # facultatif : cas retirés s'ils sont favorables
)
```

Départ de l'état final d'un phasage :

```python
ENV = CALC_COMB_NL(
    MODELE=MO, CHAM_MATER=CHMAT, CARA_ELEM=CARA,
    ETAT=_F(RESULTAT=RPHASE, NOM_CAS="G"),     # INST : défaut, le dernier instant
    EXCIT=(_F(CHARGE=APPUIS_FINAUX), _F(CHARGE=SUPERSTRUCTURE)),
    TABLE_COEF=COEF,
    AFFE=(_F(NOM_CAS="G", CHARGE=CG), _F(NOM_CAS="Q1", CHARGE=CQ1)),
    CAS_VARIABLE=("Q1",),
    COMPORTEMENT=_F(RELATION="ELAS", TOUT="OUI"),
    NB_PAS=2,
    NOM_CHAM="DEPL", NOM_CMP="DZ", GROUP_NO="MID1",
)
```

| Mot-clé | Sens |
|---|---|
| `MODELE`, `CHAM_MATER`, `CARA_ELEM` | comme dans `STAT_NON_LINE` |
| `EXCIT` | charges de coefficient 1 dans chaque combinaison (croissantes de 0 à 1 sans `ETAT`, constantes avec `ETAT`) ; `TYPE_CHARGE='SUIV'` pour une charge suiveuse (pression `PRES_REP` sur la géométrie courante), `FIXE_CSTE` par défaut |
| `TABLE_COEF` | table de `CALC_COMB_EUROCODE` au format `POST_COMBINAISON` |
| `NOM_COMB` | combinaisons calculées (défaut : toutes les lignes de la table) |
| `CAS_VARIABLE` | cas des actions variables, retirés de chaque combinaison par sous-ensembles (au plus 6 présents par combinaison) |
| `ETAT` | `RESULTAT` (evol_noli de départ), `INST` (défaut : dernier instant), `NOM_CAS` (cas déjà présents dans l'état), `DUREE` (durée du calcul, défaut 1) |
| `AFFE` | charges de chaque cas de la table (un cas peut regrouper plusieurs charges) ; `TYPE_CHARGE` comme sous `EXCIT`, pour toutes les charges du cas |
| `COMPORTEMENT`, `CONVERGENCE`, `NEWTON` | comme dans `STAT_NON_LINE` (`NEWTON=_F(PREDICTION="ELASTIQUE")` pour une décharge plastique depuis l'état) |
| `NB_PAS` | nombre de pas de chaque calcul, les charges allant de leur valeur de départ à leur valeur combinée |
| `NOM_CHAM` | `DEPL`, `REAC_NODA`, `SIEF_ELGA`, `EFGE_ELNO`, `SIEF_ELNO` ou `EFGE_NOEU` (calculés au besoin par `CALC_CHAMP`) |
| `NOM_CMP`, `GROUP_MA`, `GROUP_NO` | comme dans `CALC_ENVELOPPE` |

La table produite est celle de `CALC_ENVELOPPE` (`EXTREMUM`, `VALE`,
`NOM_COMB` de la combinaison déterminante, puis les composantes
concomitantes).

Un cas de coefficient non nul dans une combinaison doit avoir ses charges sous
`AFFE` (erreur `COMBNL_4`) ; une même charge ne peut pas figurer dans deux cas.
Un cas de `CAS_VARIABLE` ou de `ETAT/NOM_CAS` doit être une colonne de la table
(erreur `COMBNL_7`) ; `DUREE` doit être positive (erreur `COMBNL_8`).

## Limites

- Les sous-ensembles de cas variables sont pris à pleine valeur ou absents :
  une action variable répartie dont une partie seulement est favorable doit
  être découpée en cas (par travée, par zone) pour être retirée par parties.
- Avec `ETAT`, les cas de l'état changent de coefficient sur la structure
  finale : l'incrément (γ − 1) G d'un poids posé par phases est appliqué au
  système final, comme le fait la pratique courante ; un recalcul du phasage
  majoré est nécessaire si le phasage majoré lui-même est visé.
- Avec `ETAT` et une loi visqueuse, `DUREE` est une durée physique : un temps
  court évite le fluage pendant l'application des combinaisons.
- Un champ par appel ; chaque variante coûte un calcul non linéaire complet.
- Coques en grands déplacements : `COQUE_3D` seulement, rotations inférieures
  à 2π (alarme `COMPOR1_47` de code_aster) ; la pression suiveuse n'est pas
  acceptée par `STAT_NON_LINE` sur `DKT` (`CALCUL_42`).
