# Relaxation des aciers de précontrainte : loi RELAX_EC2

`RELAX_EC2` est une loi de comportement 1D des éléments de barre
(modélisation `BARRE`) qui représente la relaxation d'un câble de
précontrainte selon l'EN 1992-1-1, 3.3.2 (7), sous une déformation
variable : la méthode du temps équivalent de l'annexe D. Elle sert aux
câbles adhérents d'un calcul pas à pas, où la perte de relaxation se
combine au raccourcissement du béton (déformation instantanée, fluage,
retrait) au lieu d'être estimée à part.

Les calculs sont faits en Fortran (`bibfor/asterbridge/nm1drx.F90`, appelé
par `nmiclb` pour les éléments `MECA_BARRE`).

## Utilisation

```python
ACIER = DEFI_MATERIAU(
    ELAS=_F(E=1.95e11, NU=0.3),
    RELAX_EC2=_F(CLASSE=2.0, RHO_1000=2.5, F_PRG=1.86e9),   # COEF_TEMPS=24.0 : INST en jours
)
RES = STAT_NON_LINE(..., COMPORTEMENT=_F(RELATION="RELAX_EC2", GROUP_MA="CABLES"))
```

- `CLASSE` : 1, 2 ou 3 (expressions 3.28 à 3.30).
- `RHO_1000` : perte à 1000 h, en %.
- `F_PRG` : résistance caractéristique fpk.
- `COEF_TEMPS` : nombre d'heures par unité de temps des instants (24 par
  défaut, instants en jours).

Variables internes : `SIGRELAX` (perte de relaxation cumulée, en
contrainte) et `TEMPSEQ` (temps équivalent en fin de pas, en heures).

## Loi

Pour un acier tendu à la contrainte s0 et maintenu à longueur constante, la
perte au temps t (en heures) vaut

L(t, s0) = k ρ1000 e^(a μ) (t/1000)^(0,75 (1 − μ)) 10⁻⁵ s0, μ = s0/fpk,

avec (k, a) = (5,39 ; 6,7), (0,66 ; 9,1), (1,98 ; 8) pour les classes 1, 2
et 3. Sur un pas, l'incrément de déformation est pris au début du pas
(annexe D : déformation instantanée au temps tᵢ) :

- contrainte d'essai σtr = σ⁻ + E Δε ;
- contrainte initiale de l'étape s0 = σtr + Σ, Σ la relaxation déjà
  perdue ;
- temps équivalent tₑ tel que L(tₑ, s0) = Σ (expression D.1) ;
- perte du pas Δσpr = L(tₑ + Δt, s0) − Σ (expression D.2) ;
- σ⁺ = σtr − Δσpr.

Sous déformation constante, s0 reste la contrainte initiale et la loi
redonne exactement L(t, s0). Pas de relaxation en compression. La
matrice tangente est E (1 − dΔσpr/ds0), dérivée par différences centrées.

## Limites

- Éléments de barre seulement (pas de fibre de poutre multifibre).
- μ est borné à 1 ; la loi ne plafonne pas le temps (l'EN retient
  500 000 h pour la valeur finale).
