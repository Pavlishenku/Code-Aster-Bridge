# CALC_MATR_TANG et CALC_EFFORT_TANG

Lignes et surfaces d'influence d'une structure en grands déplacements (ponts
suspendus, haubans, poutres tendues), autour d'un état d'équilibre calculé par
`STAT_NON_LINE`.

## Principe

Une ligne d'influence est la réponse à une force unitaire. Pour une structure
dont la rigidité dépend de son état de tension (câble, poutre tendue ou
comprimée), cette réponse se calcule sur la rigidité tangente de l'état
d'équilibre sous charges permanentes, et non sur la rigidité initiale :

- `CALC_MATR_TANG` assemble la rigidité tangente cohérente à un instant d'un
  résultat non linéaire. C'est la matrice de prédiction de `STAT_NON_LINE` à
  cet état : option `RIGI_MECA_TANG` avec un accroissement de déplacement nul,
  champs d'entrée préparés comme pour `STAT_NON_LINE`. Elle contient donc la
  raideur géométrique des câbles et des poutres en `GROT_GDEP`. Les conditions
  dualisées des charges d'`EXCIT` (multiplicateurs de Lagrange) y sont ajoutées
  et les conditions éliminées (`AFFE_CHAR_CINE`) y sont portées. Les charges
  suiveuses d'`EXCIT` (`TYPE_CHARGE='SUIV'`, par exemple une pression `PRES_REP`
  sur `COQUE_3D`) y ajoutent leur raideur à l'état, avec la valeur de leur
  `FONC_MULT` à l'instant de l'état, comme dans la matrice de Newton de
  `STAT_NON_LINE`.
- `CALC_LIGNE_INFL` accepte cette matrice en `MATR_RIGI` et donne les
  déplacements et les réactions linéarisés. `CALC_SURF_INFL` l'accepte de la
  même façon (plaques et coques `COQUE_3D`, vérifiées sur un état tendu).
- `CALC_EFFORT_TANG` donne les accroissements des efforts internes
  (`SIEF_ELGA`) associés à ces déplacements. Ils sont obtenus par différence
  centrée de l'intégration du comportement autour de l'état u :

  dS = (S(u + h du) − S(u − h du)) / (2 h),

  avec h égal à `PAS_RELATIF` fois la diagonale du maillage divisée par
  max|du|. Les efforts généralisés s'en déduisent par
  `CALC_CHAMP(CONTRAINTE='EFGE_ELNO')`.

Les deux commandes sont des opérateurs Fortran : l'intégration du comportement
est celle des éléments, comme dans `STAT_NON_LINE`.

## Syntaxe

```python
RES = STAT_NON_LINE(MODELE=MO, CHAM_MATER=CHMAT, CARA_ELEM=CARA,
                    EXCIT=(_F(CHARGE=BLOC), _F(CHARGE=PERM)),
                    COMPORTEMENT=COMP, INCREMENT=_F(LIST_INST=LI))

NU = NUME_DDL(MODELE=MO, CHARGE=BLOC)
KT = CALC_MATR_TANG(
    RESULTAT=RES,              # evol_noli de STAT_NON_LINE
    INST=1.0,                  # ou NUME_ORDRE ; défaut : dernier état
    COMPORTEMENT=COMP,         # celui de STAT_NON_LINE
    NUME_DDL=NU,               # numérotation de la matrice
    EXCIT=_F(CHARGE=BLOC),     # conditions aux limites (dualisées ou éliminées)
)
LI = CALC_LIGNE_INFL(MATR_RIGI=KT, CHAM_MATER=CHMAT, CARA_ELEM=CARA,
                     GROUP_NO="CHEMIN")
EF = CALC_EFFORT_TANG(
    ETAT=_F(RESULTAT=RES, INST=1.0),  # même état que CALC_MATR_TANG
    COMPORTEMENT=COMP,
    RESULTAT=LI,               # evol_elas d'accroissements de déplacement
    PAS_RELATIF=1.0e-5,        # facultatif
)
EF = CALC_CHAMP(reuse=EF, RESULTAT=EF, CONTRAINTE="EFGE_ELNO")
```

`EF` garde les numéros d'ordre et les instants (abscisses) de `LI`. Les lignes
d'influence des efforts s'extraient par `RECU_FONCTION` comme pour un calcul
linéaire.

## Comportement des éléments en grands déplacements

Deux propriétés des éléments de code_aster interviennent dans la
vérification des résultats :

- **Câbles `CABLE`** : l'effort normal est N = EA (l² − l0²) / (2 l0²), en
  déformation de Green sur la longueur initiale. La tangente de l'élément est
  EA / l0³ d dᵀ + N / l0 I.
- **Poutres `POU_D_E` en `GROT_GDEP`** (corotationnel) :
  - l'effort normal est intégré pas à pas sur la longueur courante,
    dN = EA dl / l en fin de pas. Il dépend donc de la discrétisation en
    temps : sous un allongement ε imposé en n pas égaux, N vaut
    EA Σ (ε/n) / (1 + iε/n), et non EA ε ;
  - la tangente est la raideur de flexion d'Hermite, à laquelle s'ajoute la
    raideur géométrique cohérente T / (30 h) sur la longueur courante h.
    Le moment aux nœuds converge vers celui de la poutre tendue continue en
    (kh)² / 12, avec k² = T / EI.

## Coques

- **`COQUE_3D` en `GROT_GDEP`** : la tangente contient la raideur géométrique
  des efforts de membrane. Sur une plaque carrée tendue, les surfaces
  d'influence convergent vers la série de Navier de D∇⁴w − N∇²w = q.
  La matrice est non symétrique ; code_aster émet l'alarme
  `COMPOR1_47` (rotations limitées à 2π), sans effet ici.
- **Rotations des coques `COQUE_3D` en `GROT_GDEP`** : ces éléments lisent la
  rotation de la configuration finale dans le champ d'accroissement seul, et non
  dans la somme des deux champs comme les translations ; c'est la convention des
  opérateurs non linéaires de code_aster, quelle que soit la relation
  (`vdgnlr`, `vdpnlr`). `CALC_MATR_TANG` et `CALC_EFFORT_TANG` leur passent donc
  aux nœuds de ces mailles la rotation de l'état ajoutée à l'accroissement.
  Sans elle, la tangente d'un état courbé serait celle de l'état sans ses
  rotations : sur une plaque fléchie (flèche 0,45 h), l'influence
  de la flèche serait fausse de 3 %. Un nœud partagé avec un élément d'un autre
  type (poutre, discret), qui lirait cette rotation comme un accroissement, est
  refusé (`TANGENT_8`) ; les mailles de bord des coques (`MEBOCQ3`), sans
  raideur, sont acceptées. Il faut alors relier coques et poutres par une
  liaison entre nœuds distincts.
- **Appui simple des coques épaisses** : un appui qui ne bloque que les
  translations (appui « souple ») crée une couche limite d'ordre h/a dans une
  plaque de Reissner-Mindlin. L'écart à la plaque de Kirchhoff est alors de
  l'ordre de 1 % pour h/a = 1/100. Pour comparer à une solution de Kirchhoff,
  il faut bloquer aussi la rotation tangentielle au bord (DRX sur les bords
  x = cte, DRY sur les bords y = cte).
- **Pression suiveuse** : `PRES_REP` en `TYPE_CHARGE='SUIV'` sur `COQUE_3D`
  ajoute sa raideur (option `RIGI_MECA_PRSU_R`). Sans elle, l'influence d'un
  anneau sous pression hydrostatique à mi-charge critique serait fausse de
  19 %.
- **Plaques `DKT`, `DST`, `Q4G` en `GROT_GDEP`** : refusées (`TANGENT_7`). Leur
  tangente, écrite dans le repère actualisé de l'élément, ne contient pas la
  raideur géométrique : sur la plaque tendue, l'influence obtenue est celle de
  la plaque sans tension (écart de 70 %). L'équilibre non linéaire de ces
  éléments est juste ; seule la matrice est incomplète. Une raideur
  géométrique ajoutée sans précaution n'est pas la linéarisation exacte de
  leurs efforts internes en grandes rotations, et dégrade la convergence de
  `STAT_NON_LINE` sur des cas officiels (`ssnl502e`, `ssnl502f`). Le défaut est
  décrit pour EDF dans `asterbridge/signalements/dkt_grot_gdep.md`. Il faut
  modéliser les coques par `COQUE_3D`. `STAT_NON_LINE` refuse déjà la pression
  suiveuse sur `DKT` (`CALCUL_42`).

## Limites

- L'état doit provenir de `STAT_NON_LINE`, avec les champs `DEPL`,
  `SIEF_ELGA` et `VARI_ELGA`, plus `STRX_ELGA` pour les poutres.
  `COMPORTEMENT` doit être celui du calcul.
- La réponse est linéarisée autour de l'état : la superposition des lignes
  d'influence n'est exacte que pour de petits accroissements. La vérification
  non linéaire des placements retenus fait l'objet du lot NL2 de la feuille de
  route.
- Le contact et le pilotage ne sont pas pris en compte dans la matrice. Les
  charges suiveuses ne le sont que si elles sont dans `EXCIT` avec
  `TYPE_CHARGE='SUIV'`. Les conditions imposées non nulles de l'état restent
  celles de `EXCIT`. Dans une ligne d'influence, elles doivent être nulles.
- Différence centrée : l'erreur relative est en h². Elle reste inférieure à
  1e-10 avec `PAS_RELATIF` = 1e-5 sur les cas étudiés. Un comportement non
  régulier à l'état (plasticité au seuil) rend la dérivée unilatérale.
- `CALC_LIGNE_INFL` avec `EFFET` (Müller-Breslau) s'appuie sur la rigidité
  élastique des poutres : sur la rigidité tangente, il faut l'utiliser sans
  `EFFET` et passer les efforts par `CALC_EFFORT_TANG`.
- Maillages parallèles (`ParallelMesh`) : hors périmètre (usage sur une seule
  machine).
- Raidisseurs de dalle orthotrope modélisés en coques qui se raccordent hors
  d'un même plan : la raideur géométrique de la jonction dépend de l'élément
  (écarts de 11 à 28 % entre logiciels, arXiv 2609.22656) ; elle n'est pas
  vérifiée ici.
