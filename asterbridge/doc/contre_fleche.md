# Contre-flèche de fabrication

`CALC_CONTRE_FLECHE` (opérateur Fortran `op0025`) calcule une passe de la
contre-flèche de fabrication : la géométrie à donner à la structure pour que,
sous les charges d'un résultat (en général le cas permanent), sa position
déformée atteigne une géométrie cible.

## Principe

Le résultat est calculé sur la géométrie de fabrication courante x. La
géométrie cible x_t est donnée par un maillage de mêmes noeuds
(`MAILLAGE_CIBLE`, en général le maillage d'origine). Chaque noeud de
`GROUP_NO` est déplacé selon la direction unitaire e de l'écart de sa
position déformée :

x_nouveau = x − ((x + u − x_t) · e) e,

soit le point fixe à gain unité c ← c − (z_déformé − z_cible) sur la
contre-flèche c = (x − x_t) · e. Les autres noeuds sont conservés. Le
résultat est un nouveau maillage (copie de celui du résultat, groupes
compris). L'écart maximal de la passe est imprimé.

Pour une analyse linéaire, la première passe donne la contre-flèche à un
terme du second ordre près (les pentes changent la géométrie) ; deux ou
trois passes l'annulent. Pour un tablier suspendu, le couplage avec les
suspentes et le câble ralentit la convergence.

## Utilisation

Le modèle, les caractéristiques (`CARA_ELEM` oriente les poutres d'après la
géométrie) et les charges sont reconstruits sur chaque maillage de
fabrication ; la boucle s'écrit dans le fichier de commandes :

```python
def analyse(ma):
    mo = AFFE_MODELE(MAILLAGE=ma, ...)
    ...
    return MECA_STATIQUE(MODELE=mo, ...)

MA_FAB = MA_CIBLE
for passe in range(3):
    RES = analyse(MA_FAB)
    MA_FAB = CALC_CONTRE_FLECHE(
        RESULTAT=RES,
        MAILLAGE_CIBLE=MA_CIBLE,
        GROUP_NO="TABLIER",
        DIRECTION=(0.0, 0.0, 1.0),   # défaut
        NUME_ORDRE=1,                 # défaut : dernier numéro d'ordre
    )
```

- **Noeuds bloqués** : un noeud dont le déplacement selon e est imposé ne
  peut pas rejoindre sa cible ; son écart reste celui de la géométrie.
- **Arrêt** : l'écart imprimé à chaque passe permet de fixer le nombre de
  passes ; il peut aussi être recalculé dans le fichier de commandes à
  partir des coordonnées et du champ `DEPL`.
