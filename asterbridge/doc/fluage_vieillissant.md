# Fluage vieillissant des fibres de béton : `BETON_FLUA_VIEIL`

`BETON_FLUA_VIEIL` est une relation de comportement 1D pour les fibres des
poutres multifibres (`POU_D_EM`, `POU_D_TGM`). Elle applique le principe de
superposition des règlements (EC2 annexe B, fib 2010, BPEL) avec une
fonction de fluage représentée par une chaîne de Kelvin vieillissante :

ε(t) − ε_r(t) − ε_th(t) = ∫ dσ(t')/E(t') + Σ_i ∫ J_i(t') (1 − exp(−(t − t')/τ_i)) dσ(t')

- E(t) : module vieillissant ;
- J_i(t) : souplesses vieillissantes des chaînons, de temps de retard τ_i ;
- ε_r(t) : retrait imposé ;
- ε_th : dilatation thermique (`ELAS`, `ALPHA`).

Une chaîne de `CALC_CHAINE_KELVIN` (forme produit A(t0) Σ a_i) correspond à
J_i(t) = A(t) a_i.

## Intégration

Sur chaque pas de temps, la contrainte est supposée linéaire et J_i, E
sont pris au milieu du pas. Chaque chaînon est intégré exactement
(méthode exponentielle de Bažant, 1971) :

- β_i = exp(−Δt/τ_i), λ_i = τ_i (1 − β_i)/Δt ;
- u_i⁺ = β_i u_i⁻ + J_i λ_i Δσ (variable interne `UKELi`) ;
- Δσ = (Δε − Δε_r − Σ (1 − β_i) u_i⁻) / (1/E + Σ J_i (1 − λ_i)).

La loi est linéaire : aucune itération locale ; le module tangent est le
dénominateur inversé. Le résultat est exact, quel que soit le pas, pour une
contrainte constante par morceaux après chargement et des J_i, E constants ;
sinon l'erreur de discrétisation est d'ordre deux en Δt.

## Utilisation

Les temps (`INST`, τ_i) sont dans l'unité du calcul, par exemple en jours.
Les fonctions de la loi sont évaluées à l'âge du béton, INST − `INST_ORIG`,
où `INST_ORIG` est une variable interne : nulle par défaut (l'âge est alors
`INST`), elle est fixée à la naissance d'un groupe par `CALC_PHASAGE`
(`ACTIVER/AGE`), ou par un état initial `ETAT_INIT/VARI`.

```python
BET = DEFI_MATERIAU(
    ELAS=_F(E=33.0e9, NU=0.2),            # rigidité de la section, masse
    BETON_FLUA_VIEIL=_F(
        TAUX_1=1.0, J1=FJ1,               # jusqu'à 16 chaînons TAUX_i / Ji
        TAUX_2=10.0, J2=FJ2,              # Ji : fonctions de INST (DEFI_CONSTANTE,
        ...                               #      DEFI_FONCTION ou FORMULE)
        E=FE,                             # facultatif : E(INST), sinon E de ELAS
        RETRAIT=FRET,                     # facultatif : retrait ε_r(INST) (négatif)
    ),
)
COMPF = DEFI_COMPOR(
    GEOM_FIBRE=GF, MATER_SECT=BET,
    MULTIFIBRE=_F(GROUP_FIBRE="BETON", MATER=BET, RELATION="BETON_FLUA_VIEIL"),
)
RESU = STAT_NON_LINE(..., COMPORTEMENT=_F(RELATION="MULTIFIBRE", GROUP_MA="TABLIER"))
```

Chaîne d'une loi réglementaire (EC2, forme produit) :

```python
LOI = CALC_LOI_DIFFEREE(REGLEMENT="EC2", ..., AGE_CHARGEMENT=(7.0, 28.0, 90.0),
                        DUREE=[10.0 ** (k / 6.0) for k in range(25)])
KEL = CALC_CHAINE_KELVIN(TABLE=LOI).EXTR_TABLE().values()
# J_i(t) = J_KELVIN_i x A(t), A(t) = beta(t)/beta(7) pour l'EC2 (B.5, B.9)
```

Loi sans forme produit (fib 2010) : `AMPLITUDE="CHAINON"` donne J_i à chaque âge
de la table (`AGE_CHARG`, `TAU`, `J_KELVIN`) ; chaque J_i devient une fonction de
l'âge, interpolée en logarithme de l'âge.

Variables internes : `UKEL1` à `UKEL16`, `EPSFLU` (déformation de fluage
cumulée), `EPSRET` (retrait imposé), `INST_ORIG` (origine des âges).

## Limites

- **Éléments** : fibres des poutres multifibres seulement ; toute autre
  modélisation est refusée (message `FLUVIEIL_3`).
- **Linéarité** : fluage linéaire ; pas de majoration pour σ > 0,45 fck, pas
  de fissuration ni d'écrouissage. Une fibre en traction flue comme en
  compression.
- **Retrait** : imposé comme une fonction du temps, identique pour toutes les
  fibres d'un même matériau.
- **Chaîne** : la qualité de la fonction de fluage dépend de l'ajustement ;
  la forme produit ne convient pas au fib 2010 sur plusieurs âges
  (`AMPLITUDE='CHAINON'`, voir `lois_differees.md`) ; avec des amplitudes par
  chaînon, les âges de la table doivent être rapprochés.
