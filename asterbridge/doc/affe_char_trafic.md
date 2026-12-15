# AFFE_CHAR_TRAFIC

Macro-commande (Python) qui applique comme chargement code_aster le
placement de trafic le plus défavorable trouvé par `CALC_TRAFIC` sur une
ligne d'influence. Le calcul (règle du levier, intégrales des charges
uniformes) est fait par `CALC_TRAFIC` (Fortran) ; la macro-commande ne fait
qu'affecter les forces aux noeuds.

## Principe

1. `CALC_LIGNE_INFL` sur le chemin `GROUP_NO` : une ligne d'influence par
   effet, d'abscisses les noeuds du chemin (sommes des cordes).
2. `CALC_TRAFIC(..., DETAIL='OUI')` : pour chaque ligne, charge et extrême,
   forces nodales équivalentes aux abscisses de la ligne (`RANG`, `ABSC`,
   `FORCE`).
3. `AFFE_CHAR_TRAFIC` : la force de rang k va au k-ième noeud de `GROUP_NO`,
   selon `DIRECTION` (verticale descendante par défaut). Les abscisses sont
   contrôlées contre le chemin (`PRECISION`).
4. `MECA_STATIQUE` avec ce chargement : l'effet visé vaut l'extrême de
   `CALC_TRAFIC`, et les autres effets sont les effets concomitants.

## Syntaxe

```python
TAB = CALC_TRAFIC(LIGNE_INFL=_F(FONCTION=MMIL, NOM="M_MIL"),
                  CHARGE=_F(NOM="LM1", MODELE="LM1"), DETAIL="OUI")
CH = AFFE_CHAR_TRAFIC(
    MODELE=MO, TABLE=TAB, LIGNE="M_MIL", CHARGE="LM1",
    EXTREMUM="MIN",                 # ou "MAX" (défaut)
    GROUP_NO="CHEMIN",              # mêmes noeuds, même ordre que CALC_LIGNE_INFL
    DIRECTION=(0.0, 0.0, -1.0),     # défaut
)
RES = MECA_STATIQUE(MODELE=MO, CHAM_MATER=CHMAT, CARA_ELEM=CARA,
                    EXCIT=(_F(CHARGE=APPUIS), _F(CHARGE=CH)))
```

## Conditions d'emploi

- La ligne vient de `CALC_LIGNE_INFL` sur les mêmes noeuds, dans le même
  ordre ; sinon les abscisses ne correspondent pas et la commande s'arrête.
- Une ligne donnée par une table de `CALC_LIGNE_INFL` (`EFFET`) a ses charges
  à leurs positions réelles, sans rang : elles s'appliquent dans les poutres
  par `CALC_CHAR_BARRE(TRAFIC=...)` puis `AFFE_CHAR_BARRE`
  (`charges_barres.md`), et la commande s'arrête (`CHARTRAFIC_5`).
- Charges disponibles : toutes celles de `CALC_TRAFIC` sur lignes (convois,
  LM1, LM2, charge répartie, Bc, Bt, Mc120, véhicule généralisé, A(l), LM71,
  SW/0, SW/2) et sur les surfaces de `CALC_SURF_INFL`.
- Sur une surface, `GROUP_NO` est le groupe de la surface : la force de rang
  k va au k-ième noeud du groupe, dont les coordonnées X et Y sont
  contrôlées contre `ABSC` et `ORDONNEE`.
- Un extrême atteint sans charge (tablier vide) ne donne aucune force : la
  commande s'arrête.
- Un groupe de noeuds `_TRAFIC_nnnnnn` par noeud chargé est ajouté au
  maillage.
