# Lois différées réglementaires du béton et des armatures

`CALC_LOI_DIFFEREE` (opérateur Fortran `op0067`, module `delayed_module`)
évalue les propriétés différées d'un béton selon un règlement, en table :
résistance et module en fonction de l'âge, coefficient et fonction de
fluage, retraits endogène et de dessiccation, et relaxation d'une armature
de précontrainte tendue à l'âge de chargement. Ces valeurs servent à
vérifier une loi de fluage, à en ajuster les paramètres et à calculer les
pertes de précontrainte.

## Règlements

| `REGLEMENT`   | Texte                                                     | Fluage                                   | Retrait                                 | Relaxation                  |
|---------------|-----------------------------------------------------------|------------------------------------------|-----------------------------------------|-----------------------------|
| `EC2`         | EN 1992-1-1, 3.1.2, 3.1.4, 3.3.2 et annexe B              | B.1 à B.9                                | (3.9) à (3.13), B.2                     | (3.28) à (3.30)             |
| `FIB_2010`    | fib Model Code 2010, 5.1.4 et 5.1.9.4                     | fluage propre et de dessiccation         | retrait endogène et de dessiccation     | —                           |
| `CEB_MC90_99` | CEB-FIP MC90 révisé 1999, d'après ACI 209.2R-08, A.3      | A-74 à A-84                              | A-61 à A-69                             | —                           |
| `BPEL`        | BPEL 91 révisé 99, 2.1.1, 2.1.42, 3.3.2 et annexe 1       | K_fl · f(t − t1)                         | ε_r r(t), sans partition                | 3.3.23 et loi r(j) 3.3.24   |

La température est prise égale à 20 °C : les âges ne sont pas corrigés de
la température. La classe de ciment `CIMENT` (S, N, R) correspond à SL, N/R
et RS du CEB-MC90, et à 32,5 N, 32,5 R/42,5 N et 42,5 R/52,5 du fib 2010.

Chaque coefficient de fluage est rapporté au module de son règlement, et la
fonction de fluage vaut J(t, t0) = 1/E0(t0) + φ(t, t0)/E_ref :

| `REGLEMENT`   | E0(t0)          | E_ref (colonne `E_REF`)         |
|---------------|-----------------|---------------------------------|
| `EC2`         | 1,05 Ecm(t0)    | Ec = 1,05 Ecm (3.1.4(2))        |
| `FIB_2010`    | Eci(t0)         | Eci à 28 jours                  |
| `CEB_MC90_99` | Ecm(t0)         | Ecm à 28 jours                  |
| `BPEL`        | Eij(t0)         | Ei28 (déformation conventionnelle σ/Ei28) |

## Utilisation

```python
TAB = CALC_LOI_DIFFEREE(
    REGLEMENT="EC2",              # "FIB_2010", "CEB_MC90_99" ou "BPEL"
    F_CK=35.0e6,                  # Pa ; fc28 pour le BPEL (≤ 60 MPa)
    HUMIDITE=70.0,                # % (≥ 40 % hors BPEL)
    AIRE=0.24, PERIMETRE=2.0,     # section et périmètre exposé au séchage
    CIMENT="N",                   # "S", "N" ou "R"
    GRANULAT="QUARTZITE",         # hors BPEL : "BASALTE", "CALCAIRE", "GRES"
    AGE_SECHAGE=3.0,              # hors BPEL : début du séchage (jours)
    # POURC_ARMATURE=0.01,        # BPEL : rapport As/B des armatures adhérentes
    AGE_CHARGEMENT=(7.0, 28.0),   # jours
    AGE=(7.0, 28.0, 100.0, 365.0, 10000.0),   # ou DUREE=(...) : t = t0 + durée
    ACIER=_F(SIGMA_INIT=1400.0e6, F_PK=1860.0e6, RHO_1000=2.5,
             CLASSE_RELAX=2),     # BPEL : TYPE_RELAX="TBR", "RN" ou "AUTRE"
)
```

Dimensions déduites : rayon fictif h0 = 2 A/u (mm) pour l'EC2, le fib et le
CEB-MC90, rayon moyen rm = A/u (cm) pour le BPEL.

Table, une ligne par couple (t0, t) avec t ≥ t0 :

- `AGE_CHARG`, `AGE` : t0 et t (jours) ;
- `F_CM` : fcm(t) (fcj caractéristique pour le BPEL) ; `E` : module à l'âge t ;
  `E_REF` : module de référence de φ ;
- `PHI` : φ(t, t0) ; `J` : fonction de fluage (1/Pa) ;
- `EPS_CS` : retrait total à l'âge t (négatif) ; `EPS_CA`, `EPS_CD` : retraits
  endogène et de dessiccation (sans objet pour le BPEL) ;
- `DSIG_PR` (avec `ACIER`) : perte par relaxation au temps t − t0 après la
  mise en tension. EC2 : (3.28) à (3.30) avec 24 (t − t0) heures. BPEL :
  perte finale 6/100 ρ1000 (μ − μ0) σpi, μ0 = 0,43 (TBR), 0,30 (RN) ou 0,35,
  multipliée par r(t − t0).

## Domaine et limites

- **Humidité** : au moins 40 % pour l'EC2, le fib et le CEB-MC90 (message
  `DIFFERE_2`). Au-delà de 99 βs1, le fib et le CEB-MC90 donnent un
  gonflement (βRH = 0,25).
- **Fluage non linéaire** : la majoration pour σc > 0,45 fck(t0) (EC2 B.10,
  fib 5.1-74) n'est pas appliquée ; φ est le coefficient linéaire.
- **Température et fumée de silice** : ni correction de température des âges,
  ni lois des bétons à hautes performances de l'EN 1992-2 (annexe B).
- **BPEL** : fc28 ≤ 60 MPa (message `DIFFERE_3`) ; le module différé et la
  partition du retrait ne sont pas fournis.
- **Relaxation** : à température ordinaire ; l'interaction avec le fluage et
  le retrait (pertes différées couplées) relève du chantier précontrainte.

## Ajustement d'une chaîne de Kelvin : `CALC_CHAINE_KELVIN`

`CALC_CHAINE_KELVIN` (opérateur Fortran `op0074`, module `kelvin_module`)
représente la fonction de fluage C(t, t0) = φ(t, t0)/E_ref d'une table de
`CALC_LOI_DIFFEREE` par une chaîne de Kelvin à amplitude vieillissante :

C(t, t0) ≈ A(t0) Σ J_i (1 − exp(−(t − t0)/τ_i)),

avec J_i ≥ 0, A = 1 au premier âge de chargement de la table. Les écarts
relatifs (modèle − C)/C sont minimisés aux moindres carrés en alternant un
calcul de J_i par moindres carrés positifs (algorithme NNLS de Lawson et
Hanson, 1974) et un calcul direct de A(t0) à chaque âge de chargement.

```python
LOI = CALC_LOI_DIFFEREE(REGLEMENT="EC2", ..., AGE_CHARGEMENT=(7.0, 28.0, 90.0),
                        DUREE=[10.0 ** (k / 6.0) for k in range(25)])   # 1 à 1e4 jours
KEL = CALC_CHAINE_KELVIN(
    TABLE=LOI,
    # TAU=(...),        # jours ; défaut : demi-décades d'une décade sous la plus
    #                   # courte durée à une décade au-delà de la plus longue
    PRECISION=0.05,     # alarme KELVIN_4 au-delà de cet écart relatif
)
```

Table : une ligne par chaînon (`NUME_ORDRE`, `TAU` en jours, `J_KELVIN` en
1/Pa) et une ligne par âge de chargement (`AGE_CHARG`, `COEF_VIEIL` = A(t0),
`ERREUR_MAX` = écart relatif maximal sur les points de cet âge).

- **Formes produit** : l'EC2, le CEB-MC90 et le BPEL écrivent φ comme un
  produit B(t0) f(t − t0). Avec les mêmes durées à chaque âge de chargement
  (mot-clé `DUREE`), A(t0) = B(t0)/B(t0,1) exactement, quelle que soit la
  qualité de l'ajustement de f : seule la chaîne approche la loi. Le fib
  2010 (fluage propre logarithmique, exposant γ(t0)) n'est pas de cette
  forme : la chaîne y est un compromis entre les âges, dont `ERREUR_MAX`
  donne l'écart. Il atteint 62 % entre 7 et 90 jours (fck = 50 MPa) : la
  forme produit ne convient au fib que pour un seul âge de chargement ou
  des âges voisins ; `AMPLITUDE='CHAINON'` lève cette limite.
- **Amplitudes propres à chaque chaînon** (`AMPLITUDE='CHAINON'`) :
  C(t, t0) ≈ Σ J_i(t0) (1 − exp(−(t − t0)/τ_i)), J_i(t0) ≥ 0, ajustée à chaque
  âge de chargement par moindres carrés positifs. `LISSAGE` (défaut 1e-3)
  pénalise les différences secondes du spectre, pour que les J_i varient
  régulièrement d'un âge à l'autre. L'écart sur le fib 2010 à 7, 28 et 90 jours
  descend sous 2e-4. Les fonctions J_i(t0) passées à
  `BETON_FLUA_VIEIL` sont interpolées entre les âges de la table : donner des
  âges rapprochés.
- **Densité des points** : l'écart n'est contrôlé qu'aux points de la
  table. Donnez plus de durées que de temps de retard (au moins deux à
  trois par décade), sans quoi la chaîne interpole les points et oscille
  entre eux. Le message `KELVIN_3` refuse une table plus courte que `TAU`.
- **Usage** : pour un seul âge de chargement, `BETON_GRANGER` reçoit
  J_i = A(t0) `J_KELVIN` et TAUX_i = `TAU` (converti dans l'unité de temps
  du calcul). La loi 1D de fluage vieillissant des poutres multifibres,
  `BETON_FLUA_VIEIL`, utilise directement J_i, τ_i et A(t0)
  (`fluage_vieillissant.md`).

## Utilisation d'une chaîne dans un calcul

Une chaîne ajustée s'utilise directement dans les fibres de béton des poutres
multifibres par la relation `BETON_FLUA_VIEIL` : voir
`fluage_vieillissant.md`.
