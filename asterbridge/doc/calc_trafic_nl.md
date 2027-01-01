# CALC_TRAFIC_NL

Placement des charges de trafic sur une structure en grands déplacements (pont
suspendu, haubans, câbles tendus), vérifié par des calculs non linéaires.

## Principe

Pour une structure géométriquement non linéaire, la superposition ne vaut plus :
l'effet d'un convoi n'est pas la somme des ordonnées de la ligne d'influence
multipliées par les charges. La ligne d'influence calculée sur la rigidité
tangente de l'état permanent (`CALC_MATR_TANG`) reste la dérivée de l'effet par
rapport à une charge : elle donne le placement le plus défavorable au premier
ordre, mais pas sa valeur.

`CALC_TRAFIC_NL` enchaîne, à chaque itération k :

1. la ligne ou la surface d'influence de l'effet sur la rigidité tangente de
   l'état k (`CALC_MATR_TANG`, `CALC_LIGNE_INFL` ou `CALC_SURF_INFL`, et
   `CALC_EFFORT_TANG` pour un effort) ;
2. le placement de la charge sur cette ligne ou surface (`CALC_TRAFIC`, avec le
   détail du placement) ;
3. le calcul non linéaire de ce placement à partir de l'état permanent
   (`AFFE_CHAR_TRAFIC`, `STAT_NON_LINE` avec `ETAT_INIT`) ; l'effet du trafic est
   la différence entre l'état chargé et l'état permanent.

L'état k + 1 est l'état chargé du placement k : autour de lui, la ligne tangente
est la dérivée de l'effet au voisinage de la solution, et le placement qu'elle
donne est le meilleur au premier ordre. L'itération s'arrête dès qu'un placement
est proposé une seconde fois :

- s'il s'agit du placement de l'itération précédente, l'itération a convergé ;
- sinon les placements forment un cycle (alarme `TRAFICNL_2`).

Dans tous les cas, le placement retenu est le plus défavorable des placements
calculés en non linéaire.

Plusieurs charges de trafic (`CHARGE`) sont traitées dans le même appel : chacune
a sa propre itération, la ligne ou la surface de l'état permanent étant
calculée une seule fois. La charge déterminante est celle dont le placement
retenu est le plus défavorable (colonne `ENVELOPPE`, résultat `RESU_NL`). Ce n'est pas une recherche exhaustive : le résultat
est un optimum local de l'effet non linéaire, dont le voisinage est celui du
placement linéaire.

Les calculs (rigidité tangente, lignes d'influence, placement, calcul non
linéaire) sont ceux des opérateurs Fortran ; la macro-commande ne fait que les
enchaîner.

## Syntaxe

```python
RES = STAT_NON_LINE(...)            # état permanent, jusqu'à l'instant t0

TAB = CALC_TRAFIC_NL(
    ETAT=_F(RESULTAT=RES, INST=1.0),          # état permanent (dernier instant par défaut)
    EXCIT=(_F(CHARGE=BLOC), _F(CHARGE=PERM)), # charges de l'état permanent
    COMPORTEMENT=_F(RELATION="CABLE", DEFORMATION="GROT_GDEP", TOUT="OUI"),
    CONVERGENCE=_F(RESI_GLOB_RELA=1.0e-10),   # facultatif, comme STAT_NON_LINE
    NB_PAS=5,                                 # pas de chargement du trafic
    INFLUENCE="LIGNE",                        # ou "SURFACE" (grille de noeuds)
    GROUP_NO="CHEMIN",                        # chemin de roulement, ou grille
    DIRECTION=(0.0, 0.0, -1.0),
    EFFET=_F(NOM_CHAM="DEPL", GROUP_NO="N6", NOM_CMP="DZ"),
    EXTREMUM="MIN",
    CHARGE=(_F(NOM="V3", ABSC_ESSIEU=(0, 1.5, 3), CHARGE_ESSIEU=(30e3, 60e3, 60e3)),
            _F(NOM="LM2", MODELE="LM2")),
    ITER_MAXI=10,
    PRECISION=1.0e-6,
    RESU_NL=CO("RTRAF"),                      # facultatif : calcul du placement déterminant
)
```

Sur une surface d'influence (dalle, réseau de câbles), `GROUP_NO` est la grille
de `CALC_SURF_INFL` et `CHAUSSEE` les bornes transversales de la chaussée,
comme dans `CALC_TRAFIC` :

```python
TAB = CALC_TRAFIC_NL(
    ...,
    INFLUENCE="SURFACE",
    GROUP_NO="GRILLE",
    CHAUSSEE=(1.0, 6.0),
    VEHICULE=_F(NOM="V2", ABSC_ESSIEU=(0, 2), CHARGE_ESSIEU=(100e3, 100e3),
                ECART_ROUE=2.0, LARGEUR=2.0),
    CHARGE=_F(NOM="V2", VEHICULE="V2", NB_FILE=1),
)
```

| Mot-clé | Sens |
|---|---|
| `ETAT` | résultat `evol_noli` de l'état permanent et instant t0 |
| `EXCIT` | charges de l'état permanent, reprises dans chaque calcul non linéaire et dans la rigidité tangente ; `TYPE_CHARGE='SUIV'` pour une charge suiveuse (pression), `FIXE_CSTE` par défaut |
| `COMPORTEMENT`, `CONVERGENCE` | comme dans `STAT_NON_LINE` |
| `NB_PAS` | nombre de pas de l'application du trafic, de t0 à t0 + 1 |
| `INFLUENCE` | `LIGNE` (défaut, `CALC_LIGNE_INFL`) ou `SURFACE` (`CALC_SURF_INFL`) |
| `GROUP_NO`, `DIRECTION` | chemin ou grille, et direction de la charge, comme dans `CALC_LIGNE_INFL` ou `CALC_SURF_INFL` |
| `CHAUSSEE` | sur une surface, bornes transversales (Y global) de la chaussée |
| `EFFET` | effet étudié : `DEPL` ou `REAC_NODA` en un nœud, `EFGE_ELNO` en une section (maille et nœud), `SIEF_ELGA` en un point de Gauss |
| `EXTREMUM` | `MAX` ou `MIN` |
| `CHARGE`, `VEHICULE` | charges de trafic, comme dans `CALC_TRAFIC` : une itération par charge |
| `ITER_MAXI` | nombre maximal d'itérations (alarme `TRAFICNL_3` s'il est atteint) |
| `PRECISION` | tolérance relative pour reconnaître deux placements identiques |
| `RESU_NL` | résultat non linéaire du placement déterminant (toutes charges), de t0 à t0 + 1 |

## Table produite

Une ligne par charge et par itération :

| Paramètre | Contenu |
|---|---|
| `CHARGE` | nom de la charge de trafic |
| `NUME_ITER` | numéro d'itération |
| `EFFET_TANG` | effet du placement sur la ligne tangente de l'état k |
| `EFFET_NL` | effet non linéaire du placement (différence à l'état permanent) |
| `ABSC`, `SENS` | position et sens du convoi donnés par `CALC_TRAFIC` |
| `ORDONNEE` | sur une surface, ordonnée du centre de la file donnée par `CALC_TRAFIC` |
| `RETENU` | `OUI` pour le placement retenu de la charge, sur la ligne de l'itération qui l'a calculé |
| `CONVERGE` | `OUI` si l'itération de la charge a convergé, `NON` en cas de cycle ou d'arrêt |
| `ENVELOPPE` | `OUI` pour le placement retenu de la charge déterminante |

L'écart entre `EFFET_TANG` à la première itération et `EFFET_NL` mesure l'erreur
d'un calcul linéarisé autour de l'état permanent.

## Limites

- Un seul effet par appel ; les charges sont placées séparément, chacune sur sa
  propre itération (pas de charges simultanées de natures différentes, comme
  les tandems et la charge répartie, autrement que dans un même modèle de
  charge de `CALC_TRAFIC`).
- Le placement est cherché au premier ordre autour des états calculés : il n'y a
  pas de garantie d'optimum global non linéaire (cycle signalé).
- Lignes et surfaces d'influence aux nœuds (`CALC_LIGNE_INFL`,
  `CALC_SURF_INFL`) : sur une surface, la file est placée sur la surface
  bilinéaire par maille de la grille.
- Chaque itération coûte un calcul non linéaire complet.
