# Extrémités de barres : relâchements et excentrements

code_aster n'offre ni relâchement d'extrémité de poutre (rotule, glissière)
ni excentrement rigide d'extrémité. L'usage est de doubler les noeuds à la
main dans le mailleur, puis d'écrire les relations cinématiques. Deux
commandes l'automatisent :

1. `CREA_MAILLAGE`, mot-clé `EXTR_BARRE` (routine Fortran
   `bibfor/asterbridge/cmexba.F90`) : détache les extrémités désignées des
   mailles segments en créant un nouveau noeud par extrémité, décalé de
   l'excentrement s'il y en a un.
2. `AFFE_CHAR_LIAISON_BARRE` : macro-commande qui applique en `LIAISON_DDL`
   les relations calculées par `CALC_LIAISON_BARRE` (opérateur Fortran
   `op0012`) entre chaque extrémité détachée et son noeud d'origine.

## Relations

Soit S l'extrémité détachée, M le noeud d'origine, e = x_S − x_M
l'excentrement (axes globaux) et P_k le k-ième axe local de la maille
(orientation de `CARA_ELEM`). Pour chaque composante locale conservée
(toutes sauf `DDL_LIBRE`) :

- translation k : P_k · (u_S − u_M − θ_M × e) = 0 (bras rigide linéarisé) ;
- rotation k : P_k · (θ_S − θ_M) = 0.

Sans `DDL_LIBRE`, l'extrémité est liée rigidement au noeud (excentrement
pur). Avec `DDL_LIBRE`, la composante libérée l'est dans les axes locaux de
la barre :
- `DRY`, `DRZ` : rotules de flexion ;
- `DRX` : torsion ;
- `DX` : glissière axiale ;
- `DY`, `DZ` : effort tranchant.

## Syntaxe

```python
MA = CREA_MAILLAGE(
    MAILLAGE=MA0,
    EXTR_BARRE=(
        _F(GROUP_MA="TRAVEE1", GROUP_NO="PILE1"),                 # rotule
        _F(GROUP_MA="TRAVERSE", GROUP_NO="NOEUDS_POTEAUX",
           EXCENTREMENT=(0.4, 0.0, 0.0)),                         # zone rigide
    ),
)
# modèle, matériau, caractéristiques sur MA
LIAI = AFFE_CHAR_LIAISON_BARRE(
    MODELE=MO, CARA_ELEM=CARA,
    EXTR_BARRE=(
        _F(GROUP_MA="TRAVEE1", GROUP_NO="PILE1", DDL_LIBRE=("DRY", "DRZ")),
        _F(GROUP_MA="TRAVERSE", GROUP_NO="NOEUDS_POTEAUX",
           EXCENTREMENT=(0.4, 0.0, 0.0)),
    ),
)
RES = MECA_STATIQUE(..., EXCIT=(_F(CHARGE=APPUIS), _F(CHARGE=LIAI), ...))
```

Les occurrences de `AFFE_CHAR_LIAISON_BARRE` reprennent les mêmes groupes et
le même excentrement que `CREA_MAILLAGE`, et ajoutent `DDL_LIBRE`.

## Conditions d'emploi

- **Mailles** : segments à deux noeuds. Une extrémité n'est détachée qu'une
  fois.
- **Noeud d'origine** : il doit rester attaché à au moins une autre maille,
  sinon ses degrés de liberté n'existeraient plus dans le modèle. La
  commande s'arrête dans ce cas.
  - Une rotule entre deux éléments se place sur l'un des deux.
  - Sur un appui, il suffit de ne pas bloquer la rotation.
- **Excentrement** : le nouveau noeud est en x_M + e. L'axe de la barre va
  donc de ce point à son autre extrémité, comme les excentrements d'extrémité
  des logiciels de barres.
- **Noeuds créés** : ils ne portent pas de nom de groupe. On les
  post-traite par la maille, par exemple avec `POST_BARRE` à l'abscisse de
  l'extrémité.
- **Groupes ajoutés** : la macro-commande ajoute au maillage un groupe
  `_BARRE_nnnnnn` par noeud intervenant dans les relations.
- **Hypothèse** : relations linéaires (petits déplacements).
