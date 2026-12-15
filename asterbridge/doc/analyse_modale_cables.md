# Analyse modale des structures à câbles

Modes propres autour de l'état précontraint (pont suspendu, haubané, câble
tendu), avec les commandes existantes de code_aster. La macro-commande
`CALC_MODES_CABLE` enchaîne les étapes 2 à 4 (voir plus bas).

## Chaîne de calcul

1. **État d'équilibre** : `STAT_NON_LINE` avec des éléments `CABLE`,
   `RELATION='CABLE'`, `DEFORMATION='GROT_GDEP'`. Le maillage est à l'état
   libre de contrainte (longueurs à vide, par exemple celles de
   `CALC_FORME_CABLE`) et le poids propre est appliqué progressivement.
   `N_INIT` (`AFFE_CARA_ELEM`, mot-clé `CABLE`) donne la tension de départ de
   la première itération.
2. **Matrice tangente** : `CALC_MATR_ELEM(OPTION='RIGI_GEOM', SIEF_ELGA=...,
   DEPL=...)` sur les champs de l'état d'équilibre. Pour les éléments `CABLE`,
   cette option donne la rigidité **tangente complète** : rigidité élastique
   dans la configuration déformée plus rigidité géométrique de la tension.
   Pour les autres éléments (poutres, barres), on ajoute `RIGI_MECA` et, pour
   les poutres, leur `RIGI_GEOM` (`COMB_MATR_ASSE`).
3. **Masse** : `CALC_MATR_ELEM(OPTION='MASS_MECA')`.
4. **Modes** : `CALC_MODES(OPTION='PLUS_PETITE', SOLVEUR_MODAL=_F(METHODE=...))` :
   - `SORENSEN` : Arnoldi avec redémarrage implicite, par défaut ;
   - `JACOBI` : itération de sous-espaces (Bathe et Wilson) ;
   - `TRI_DIAG` : Lanczos.

Les conditions aux limites passent par `AFFE_CHAR_CINE`, à la fois dans le
calcul statique et dans l'assemblage modal.

## Macro-commande CALC_MODES_CABLE

```python
MODES = CALC_MODES_CABLE(
    RESULTAT=EQUI,                 # evol_noli de STAT_NON_LINE
    INST=1.0,                      # ou NUME_ORDRE ; dernier état par défaut
    CHAR_CINE=BLOQ,                # conditions aux limites cinématiques
    GROUP_MA_RIGI=("TABLIER", "PYLONES"),   # + RIGI_MECA (pas les CABLE)
    GROUP_MA_GEOM=("CABLES", "TABLIER"),    # + RIGI_GEOM (tout par défaut)
    OPTION="PLUS_PETITE", NMAX_FREQ=10,     # ou OPTION="BANDE", FREQ=(f1, f2)
    METHODE="SORENSEN",            # JACOBI (sous-espaces), TRI_DIAG, QZ
    MATR_RIGI=CO("KT"), MATR_MASS=CO("MM"), # matrices assemblées (facultatif)
)
```

- Matrice tangente = `RIGI_MECA` sur `GROUP_MA_RIGI` + `RIGI_GEOM` sur
  `GROUP_MA_GEOM`, calculées sur les champs `SIEF_ELGA` et `DEPL` de l'état
  choisi. Un type d'élément qui ne connaît pas une option arrête code_aster :
  - éléments `CABLE` : dans `GROUP_MA_GEOM` seulement (leur `RIGI_GEOM` est
    la tangente complète, ils n'ont pas de `RIGI_MECA`) ;
  - poutres : dans les deux groupes (rigidité géométrique sous l'effort
    normal, en géométrie initiale) ;
  - barres : dans `GROUP_MA_RIGI` seulement (pas de rigidité géométrique :
    modéliser les suspentes en `CABLE` si elle compte).
- Sans `GROUP_MA_RIGI`, la tangente est la seule `RIGI_GEOM` (câbles seuls).

## Limites et suite

- Théorie de référence des câbles peu fléchis (d/L ≤ 1/8) : terme négligé
  d'ordre (d/L)².
- Les modes 3D couplés (torsion et latéral ensemble, tablier sous le câble) ne
  sont pas comparés à une référence publiée.
- Vincent-Thomas : modes de torsion et latéraux non comparés, faute de
  données publiées (géométrie des treillis du tablier, cote du tablier sous
  les pylônes). Fréquences de référence relevées : latérales calculées
  0,1730, 0,5638 et 0,8241 Hz (symétriques), 0,5652 et 0,6429 Hz
  (antisymétriques), mesurées (EERL 77-01, tableau 7) 0,168, 0,542, 0,879,
  1,204 et 1,531 Hz ; torsion calculée 0,4494 Hz (symétrique) et 0,5959 Hz
  (antisymétrique).
- Golden Gate, latéral : longueurs des suspentes supposées ; les périodes
  publiées ne sont pas vérifiées.
- Poutres : rigidités élastique et géométrique en géométrie initiale
  (déplacements du tablier petits devant ses dimensions).
