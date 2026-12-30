# CALC_PHASAGE : phasage de construction

`CALC_PHASAGE` enchaîne les phases de construction d'un ouvrage sur un seul
modèle. Chaque phase active ou désactive des groupes de mailles, pose ou libère
des appuis, ajoute ou retire des charges. Le résultat est un `evol_noli` sur le
modèle complet, exploitable par `CALC_CHAMP`, `POST_BARRE`, `IMPR_RESU` et la
fenêtre de résultats VS Code.

Lots traités : activation sans contrainte, appuis et charges (lot 1) ; âge et
comportements différés par groupe (lot 2) ; câbles de précontrainte mis en
tension puis injectés par phase (lot 3) ; pose tangente des voussoirs et
contre-flèche de fabrication (lot 4) ; état non contraint en grands
déplacements (lot 5).

## Principe

Chaque phase est résolue par un `STAT_NON_LINE` sur le sous-modèle des groupes
actifs, à partir de l'état de la phase précédente :

- **état** : les contraintes, les variables internes et, pour les poutres
  multifibres, les déformations généralisées des groupes déjà actifs sont
  l'état initial de la phase (`ETAT_INIT/SIGM`, `VARI`, `STRX`) ; un groupe
  activé naît sans contrainte et avec des variables internes nulles. Ces champs
  sont conservés sur le modèle complet, construits sur des gabarits du
  comportement (`FieldOnCellsReal` à partir du comportement et de
  `CARA_ELEM`), qui portent les sous-points des fibres ;
- **âge** : pour `BETON_FLUA_VIEIL`, les fonctions de la loi (souplesses,
  module, retrait) sont des fonctions de l'âge INST − `INST_ORIG`. Un groupe
  activé avec `AGE` reçoit `INST_ORIG` = instant de début de la phase − `AGE` :
  il flue et se retire selon son propre âge, et son retrait antérieur à
  l'activation n'agit pas. Sans `AGE`, `INST_ORIG` = 0 et l'âge est INST ;
- **déplacements** : chaque phase calcule l'incrément de déplacement ; le
  déplacement stocké est le cumul depuis le début. Un élément activé naît dans
  la position actuelle de ses nœuds : il ne reçoit que les déplacements
  postérieurs à sa naissance ;
- **pose** : avec `POSE='PROJET'` (défaut), les nœuds nouveaux d'un groupe
  activé (ceux d'aucune maille déjà active) sont posés à leur position de
  projet ; un voussoir lié à une console déjà fléchie naît alors avec un
  pli à son nœud d'attache. Avec `POSE='TANGENTE'`, chaque partie connexe des
  nouveaux nœuds suit le mouvement de corps rigide de son unique nœud
  d'attache, en petites rotations : u = uₐ + θₐ ∧ (x − xₐ), θ = θₐ. Le voussoir
  prolonge la tangente de la console déformée, comme un voussoir réglé sur la
  console au moment de sa pose ; cette pose ne crée aucun effort ;
- **contre-flèche de fabrication** (`CONTRE_FLECHE`) : pour chaque nœud posé
  avant l'instant demandé, la table donne l'opposé du déplacement subi depuis
  sa pose, u(pose) − u(t). Fabriquer ou régler le nœud à sa position de projet
  augmentée de cette valeur l'amène à sa position de projet à l'instant t. Un
  groupe désactivé puis activé de nouveau est posé de nouveau : sa
  contre-flèche se rapporte à sa dernière pose ;
- **appuis** : un appui posé bloque l'incrément (valeur 0) ; une valeur non
  nulle donnée dans `BLOQUER` est imposée progressivement pendant sa phase
  (vérinage), puis maintenue. Un appui libéré cesse d'agir : sa réaction
  devient une force non équilibrée que `STAT_NON_LINE` redistribue dans la
  structure ;
- **éléments désactivés** : leurs efforts sont restitués de même à la
  structure restante (dépose d'un étai, d'un cintre) ;
- **charges** : une charge ajoutée est appliquée progressivement sur sa phase,
  une charge déjà présente reste entière, une charge retirée n'est plus
  appliquée (son effet inverse est repris par la structure de la phase).

- **câbles de précontrainte** (`DEFI_CABLE_BP`, câbles adhérents en barres) :
  à la phase de leur mise en tension, leurs mailles sont activées en `BARRE` et
  liées au béton par leurs relations cinématiques (`RELA_CINE_BP`). Tant qu'ils
  ne sont pas injectés, ils n'ont pas de raideur (relation `SANS`) et exercent
  sur la structure les forces de leur tension (efforts intérieurs du câble seul
  sous les contraintes de `DEFI_CABLE_BP`, comme dans `CALC_PRECONT`),
  appliquées progressivement sur la phase de mise en tension puis maintenues.
  À l'injection, ces forces sont retirées et la tension devient la contrainte
  initiale du câble (`SIGM_BPEL`) : l'équilibre ne change pas, rien ne bouge.
  Le câble prend alors le comportement donné à ses mailles dans
  `COMPORTEMENT` (élasticité, `RELAX_EC2`), à partir de variables internes
  nulles, et participe à la section : il
  subit les pertes élastiques des câbles tendus ensuite, les variations dues
  aux charges et, pour un béton qui flue, les pertes différées couplées.

Les charges sont définies sur le modèle complet. La macro-commande les
assemble une fois sur la numérotation complète, puis les restreint à celle du
sous-modèle de chaque phase (`AFFE_CHAR_MECA/VECT_ASSE`). Une charge qui
porterait sur une partie inactive est refusée (`PHASAGE_6`) au lieu d'être
perdue en silence.

### Grands déplacements

Si une occurrence de `COMPORTEMENT` porte `DEFORMATION='GROT_GDEP'`, chaque
phase est calculée en grands déplacements à partir de la configuration
déformée acquise :

- **état initial** : le déplacement cumulé est transmis à chaque phase
  (`ETAT_INIT/DEPL`), et l'incrément de la phase en est retranché au cumul ;
- **état non contraint** : un élément activé naît sans contrainte dans la
  position actuelle de ses nœuds. Pour les poutres (`POU_D_E`, `POU_D_T`,
  `POU_D_T_GD`), les déformations généralisées initiales (`STRX`) d'un groupe
  activé reçoivent l'orientation de `CARA_ELEM` (angles α, β, γ), lue dans la
  carte d'orientation des éléments ; un câble (`CABLE`) garde sa longueur à
  vide (`EPSA` du `CHAM_MATER`), sa tension dépendant de sa seule longueur
  courante. Une coque `COQUE_3D` de relation `ELAS`, dont la formulation est
  lagrangienne totale, est marquée à sa naissance (variable interne V1 = 1)
  si l'un de ses nœuds est déplacé : sa déformation est alors mesurée depuis
  sa naissance, et à la température courante. Les autres relations des coques
  sont intégrées incrémentalement (cisaillement transverse compris). Les
  plaques `DKT`, `DST`, `Q4G`, `DKTG` et `Q4GG`, formulées en rotations
  modérées autour du maillage, sont refusées (`PHASAGE_16`) ;
- **pose tangente** : en rotations finies, u = uₐ + (R(θₐ) − I)(x − xₐ),
  R étant la rotation de vecteur θₐ (formule de Rodrigues). Une partie peut
  être rattachée par un bord (nœuds reliés par les mailles de la partie,
  bord d'une coque) : uₐ et θₐ sont alors les moyennes du bord et xₐ son
  centre ;
- **appuis** : les degrés de liberté bloqués sont imposés par
  `AFFE_CHAR_CINE/EVOL_IMPO`, de leur valeur cumulée au début de la phase à
  cette valeur augmentée de l'incrément de `BLOQUER`, linéairement en temps ;
- **câbles de précontrainte** : refusés (`PHASAGE_15`), les relations de
  `DEFI_CABLE_BP` n'étant valables qu'en petits déplacements.

## Syntaxe

```python
RESU = CALC_PHASAGE(
    MODELE=MO,                 # modèle complet
    CHAM_MATER=CM,
    CARA_ELEM=CA,
    INST_INIT=0.0,
    PHASE=(
        _F(NOM="VOUSSOIR1", INST=1.0, CHARGE=PP1),
        _F(NOM="CLAVAGE", INST=2.0),
        _F(NOM="DECINTREMENT", INST=3.0, LIBERER="CINTRE"),
        _F(NOM="VERINAGE", INST=4.0, NOMBRE=2),
        _F(NOM="SUPERSTRUCTURE", INST=5.0, CHARGE=SUP, RETIRER=CHANTIER),
    ),
    ACTIVER=(
        _F(PHASE="VOUSSOIR1", GROUP_MA="S1", MODELISATION="POU_D_E"),
        _F(PHASE="CLAVAGE", GROUP_MA="CLE", MODELISATION="POU_D_E"),
    ),
    BLOQUER=(
        _F(PHASE="VOUSSOIR1", GROUP_NO="PILE", DX=0.0, DY=0.0, DZ=0.0,
           DRX=0.0, DRY=0.0, DRZ=0.0),
        _F(PHASE="VERINAGE", GROUP_NO="CULEE", DZ=0.02),
    ),
)
```

`PHASE` décrit les phases dans l'ordre ; `ACTIVER` et `BLOQUER`, au même niveau,
désignent la leur par son nom (`PHASE="CLAVAGE"`), qui doit être unique.

| Mot-clé | Rôle |
|---|---|
| `NOM`, `INST` | nom de la phase et instant de sa fin (croissant) |
| `NOMBRE` | nombre de pas égaux de la phase (défaut 1) |
| `LIST_INST` | instants de calcul de la phase (ceux compris dans la phase), à la place de `NOMBRE` |
| `ACTIVER` | groupes de mailles activés à la phase `PHASE`, avec leur modélisation, leur pose `POSE` (`PROJET` ou `TANGENTE`) et, pour `BETON_FLUA_VIEIL`, leur âge `AGE` |
| `DESACTIVER` | groupes de mailles retirés |
| `BLOQUER` | appuis posés à la phase `PHASE` : composantes et valeur imposée pendant la phase |
| `LIBERER` | groupes de nœuds dont l'appui est retiré |
| `CHARGE`, `RETIRER` | charges ajoutées, charges retirées |
| `MISE_EN_TENSION` | câbles (`DEFI_CABLE_BP`) mis en tension pendant la phase ; leurs mailles sont activées en `BARRE` |
| `INJECTION` | câbles injectés au début de la phase (mis en tension à une phase antérieure) |
| `COMPORTEMENT`, `NEWTON`, `CONVERGENCE`, `SOLVEUR` | transmis à `STAT_NON_LINE` |
| `CONTRE_FLECHE` | table produite (`TABLE=CO(...)`) de la contre-flèche de fabrication à l'instant `INST` (défaut : dernier instant calculé), pour les nœuds de `GROUP_NO` (défaut : tous les nœuds posés) |

Table `CONTRE_FLECHE` : une ligne par nœud posé avant `INST`, avec
`NUME_NOEUD`, `COOR_X`, `COOR_Y`, `COOR_Z` (position de projet), `INST_POSE`
(fin de la phase précédant la pose) et, pour chaque composante de
déplacement du modèle, u(pose) − u(`INST`).

Champs stockés à chaque pas : `DEPL` (cumulé), `SIEF_ELGA`, `VARI_ELGA`,
`STRX_ELGA` (quand les éléments en ont), nuls sur les groupes inactifs et sur
les câbles non injectés, et `REAC_NODA`. Les variables internes sont stockées
selon le comportement donné dans `COMPORTEMENT`.

Les occurrences de `COMPORTEMENT` sont restreintes à chaque phase aux groupes
actifs ; une occurrence dont aucun groupe n'est actif est ignorée pour la
phase. Une phase que rien ne charge (première phase sans charge) est résolue
avec un critère de convergence absolu (`RESI_GLOB_MAXI`), le résidu relatif
n'étant pas défini.

Câbles mis en tension, chargés, puis injectés :

```python
CAB1 = DEFI_CABLE_BP(MODELE=MO, CHAM_MATER=CM, CARA_ELEM=CA,
                     GROUP_MA_BETON="TABLIER",
                     DEFI_CABLE=_F(GROUP_MA="C1", GROUP_NO_ANCRAGE=("A1", "B1")),
                     TYPE_ANCRAGE=("ACTIF", "ACTIF"), TENSION_INIT=3.0e6,
                     RECUL_ANCRAGE=0.006)
RESU = CALC_PHASAGE(
    MODELE=MO, CHAM_MATER=CM, CARA_ELEM=CA,
    COMPORTEMENT=(_F(RELATION="MULTIFIBRE", GROUP_MA="TABLIER"),
                  _F(RELATION="RELAX_EC2", GROUP_MA="C1")),
    PHASE=(
        _F(NOM="BETON", INST=27.0, CHARGE=PP),
        _F(NOM="TENSION", INST=28.0, MISE_EN_TENSION=CAB1),
        _F(NOM="SUPERSTRUCTURE", INST=40.0, CHARGE=SUP),
        _F(NOM="INJECTION", INST=10000.0, INJECTION=CAB1, LIST_INST=LT),
    ),
    ACTIVER=_F(PHASE="BETON", GROUP_MA="TABLIER", MODELISATION="POU_D_EM"),
    BLOQUER=...,
)
```

Console construite par voussoirs posés sur la tangente, et contre-flèche de
fabrication à la fin des travaux :

```python
RESU = CALC_PHASAGE(
    MODELE=MO, CHAM_MATER=CM, CARA_ELEM=CA,
    PHASE=(
        _F(NOM="V1", INST=1.0, CHARGE=PP1),
        _F(NOM="V2", INST=2.0, CHARGE=PP2),
        _F(NOM="V3", INST=3.0, CHARGE=PP3),
    ),
    ACTIVER=(
        _F(PHASE="V1", GROUP_MA="V1", MODELISATION="POU_D_E"),
        _F(PHASE="V2", GROUP_MA="V2", MODELISATION="POU_D_E", POSE="TANGENTE"),
        _F(PHASE="V3", GROUP_MA="V3", MODELISATION="POU_D_E", POSE="TANGENTE"),
    ),
    BLOQUER=_F(PHASE="V1", GROUP_NO="PILE", DX=0.0, DY=0.0, DZ=0.0,
               DRX=0.0, DRY=0.0, DRZ=0.0),
    CONTRE_FLECHE=_F(TABLE=CO("CF")),
)
```

Phasage d'un tablier en poutres multifibres à fluage :

```python
RESU = CALC_PHASAGE(
    MODELE=MO, CHAM_MATER=CM, CARA_ELEM=CA,
    COMPORTEMENT=_F(RELATION="MULTIFIBRE"),
    PHASE=(
        _F(NOM="TRAVEE1", INST=1.0, CHARGE=PP1),
        _F(NOM="TRAVEE2", INST=29.0, CHARGE=PP2),
        _F(NOM="SERVICE", INST=10000.0,
           LIST_INST=DEFI_LIST_REEL(VALE=[29.0 * 1.2 ** k for k in range(1, 30)])),
    ),
    ACTIVER=(
        _F(PHASE="TRAVEE1", GROUP_MA="T1", MODELISATION="POU_D_EM", AGE=3.0),
        _F(PHASE="TRAVEE2", GROUP_MA="T2", MODELISATION="POU_D_EM", AGE=3.0),
    ),
    BLOQUER=...,
)
```

## Limites

- Petites déformations ; tout comportement de `STAT_NON_LINE` est accepté,
  l'âge n'étant porté que par `BETON_FLUA_VIEIL`.
- En grands déplacements, `POU_D_E` et `POU_D_T` (formulation incrémentale de
  code_aster) sont précis au premier ordre en la taille des pas : 50 pas au
  lieu de 5 divisent l'écart par 11 sur une console en grande rotation.
  `POU_D_T_GD` est exacte en rotations finies et doit être préférée pour les
  grandes rotations. Coques : `COQUE_3D` seulement (rotations inférieures à
  2π, limite de l'élément) ; la mise à jour depuis la naissance d'une coque
  `ELAS` repose sur l'état du pas précédent reconstruit par le solveur, qui
  ne reproduit la cinématique qu'à 1e-5 près en relatif sur la déformation. Les charges sont des vecteurs assemblés, donc mortes (pas
  de charge suiveuse) ; les câbles de précontrainte sont refusés.
- La modélisation d'un groupe est donnée dans `ACTIVER` : le modèle complet
  doit l'avoir affectée de la même façon.
- Une valeur imposée dans `BLOQUER` est un incrément de la phase, mesuré depuis
  la position du nœud au début de la phase.
- Les fonctions du temps de la loi sont des fonctions de l'âge : un même
  matériau sert à des groupes d'âges différents.
- Câbles adhérents maillés en `SEG2` (barres) seulement (`PHASAGE_12`) ; câbles
  extérieurs non traités.
- Tant qu'il n'est pas injecté, un câble garde la tension de `DEFI_CABLE_BP` :
  les déformations du béton entre la mise en tension et l'injection (charges,
  fluage, autres câbles) ne la modifient pas, et sa relaxation ne commence
  qu'à l'injection. Sa contrainte (`SIEF_ELGA`) est nulle jusqu'à l'injection,
  l'effort du câble étant porté par les forces de sa tension.
- Pose tangente en petites rotations (rotations finies en grands
  déplacements), par un raccord unique (un nœud, ou un bord de nœuds reliés
  par les mailles de la partie, pris en moyenne) : un groupe
  posé sur la tangente qui relie deux parties déjà construites (clavage) est
  refusé (`PHASAGE_13`) et se pose en `PROJET` ; une partie de nœuds nouveaux
  sans nœud d'attache est posée à sa position de projet.
- La contre-flèche porte sur les déplacements du calcul : différence des
  déplacements et des vecteurs rotation, qui n'est pas la rotation relative
  en grandes rotations (la translation, elle, est exacte) ; elle ne compte
  pas les écarts de fabrication ni le jeu des appareils de pose.
- `REAC_NODA` aux nœuds de la poutre liés à un câble contient les efforts des
  relations cinématiques : ce n'est une réaction d'appui qu'aux nœuds sans
  câble.
