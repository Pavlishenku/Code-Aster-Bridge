# Câbles adhérents sur un tablier en poutres : DEFI_CABLE_BP

`DEFI_CABLE_BP` accepte désormais un béton modélisé par des éléments de poutre
(`POU_D_E`, `POU_D_T`, `POU_D_EM`…) : le câble, maillé en éléments `BARRE`,
est lié à l'axe des poutres par des bras rigides. La précontrainte est alors
représentée par un câble réel et adhérent, et non par des charges
équivalentes :

- la mise en tension se fait par `CALC_PRECONT`, câble par câble ou par
  groupes, comme pour un béton en coques ou en volumes ;
- les pertes par raccourcissement élastique des câbles déjà ancrés
  apparaissent d'elles-mêmes, puisque ces câbles se déforment avec le béton ;
- les câbles participent à la raideur de la section (section homogénéisée) ;
- les pertes différées viennent du calcul pas à pas lui-même, quand le béton
  suit une loi de fluage et de retrait (`BETON_FLUA_VIEIL` sur `POU_D_EM`) et
  les câbles une loi de relaxation (`RELAX_EC2`).

C'est la modélisation des logiciels d'ouvrages d'art, à l'opposé de la
méthode simplifiée de l'EN 1992-1-1 (expression 5.46, `CALC_PERTES_PRECONT`),
qui reste disponible pour un prédimensionnement.

Les calculs sont faits en Fortran : détection du béton en poutres dans
`tomabe`, relations dans `bibfor/asterbridge/projpo.F90`, appelé par `op0180`.

## Utilisation

Rien ne change dans la syntaxe : `GROUP_MA_BETON` désigne des mailles `SEG2`
de poutres, et le béton porte `BPEL_BETON` ou `ETCC_BETON` comme pour les
autres modélisations.

```python
CAB1 = DEFI_CABLE_BP(
    MODELE=MO, CHAM_MATER=CHMAT, CARA_ELEM=CARA,
    GROUP_MA_BETON="TABLIER",
    DEFI_CABLE=_F(GROUP_MA="CAB1", GROUP_NO_ANCRAGE=("ANC1", "ANC2")),
    TYPE_ANCRAGE=("ACTIF", "ACTIF"), TENSION_INIT=1.0e6, RECUL_ANCRAGE=0.0,
)
RES = CALC_PRECONT(
    MODELE=MO, CHAM_MATER=CHMAT, CARA_ELEM=CARA,
    COMPORTEMENT=_F(RELATION="ELAS", TOUT="OUI"),
    EXCIT=_F(CHARGE=CL), CABLE_BP=CAB1, CABLE_BP_INACTIF=CAB2,
    INCREMENT=_F(LIST_INST=LINST, INST_FIN=1.0),
)
```

Le maillage du câble suit son tracé réel, à son excentricité ; il n'est pas
nécessaire qu'il partage des nœuds avec les poutres. `DEFI_MAILLAGE_CABLE`
(ci-dessous) le construit à partir du tracé.

## Liaison

Chaque nœud P du câble est rattaché à la maille de poutre dont l'axe est le
plus proche, au point X(ξ) = X1 + ξ (X2 − X1), 0 ≤ ξ ≤ 1. Avec le bras
e = P − X(ξ), trois relations lient les translations du nœud du câble aux
déplacements et rotations des deux nœuds de la maille :

u_P = Σ N_n (u_n + θ_n ∧ e),  N_1 = 1 − ξ, N_2 = ξ.

- Lorsque le nœud du câble fait face à un nœud de poutre (ξ = 0 ou 1), le bras
  est celui de ce seul nœud et la relation est exacte pour tout élément de
  poutre. C'est le maillage recommandé.
- Entre deux nœuds, l'interpolation est linéaire : exacte pour un effort
  normal et un moment uniformes ; elle transmet au béton un torseur
  statiquement équivalent aux efforts du câble.
- Un nœud du câble confondu avec un nœud de poutre ne reçoit pas de relation.

### Poutres courbes (`POU_COURBE`, mailles `SEG3`)

Sur une poutre courbe, P est rattaché au point X(s) le plus proche de l'arc de la
maille (cercle passant par ses trois nœuds), par le bras e = P − X(s). Le
déplacement et la rotation de la section en s sont ceux des fonctions de forme
statiques exactes N(s) de l'élément (déplacements de l'élément non chargé sous
des déplacements de ses nœuds extrêmes) :

u_P = [I, −e∧] N(s) d,  d les translations et rotations des deux nœuds.

L'effort du câble en P est alors porté aux nœuds par N(s)ᵀ : par le théorème de
réciprocité, ces efforts nodaux sont exacts pour l'élément, quelle que soit la
position de P sur l'arc. Les déplacements des nœuds du béton sont donc exacts
avec des nœuds du câble placés n'importe où le long d'un élément, même avec un
seul élément par arc. Les fonctions de forme dépendent de la section, de
l'orientation (`ANGL_VRIL`, `VECT_Y`) et du matériau (E, ν) : `DEFI_CABLE_BP` les
lit dans `CARA_ELEM` et `CHAM_MATER`. Les nœuds du câble en face d'un nœud
extrême reçoivent la relation du bras rigide seul, comme pour les poutres
droites. Un `GROUP_MA_BETON` peut mêler mailles `SEG2` et `SEG3`.

La table du câble est complétée comme pour les coques : `MAILLE_BETON_VOISINE`,
`NOEUD_BETON_VOISIN`, `INDICE_PROJECTION` (1 en face d'un nœud, 0 dans la
maille) et `EXCENTRICITE` (|e|).

## Limites

- Poutres droites à deux nœuds (`SEG2`) et poutres courbes `POU_COURBE` (`SEG3`) ;
  un même `GROUP_MA_BETON` ne mêle pas poutres et coques ou volumes.
- `REAC_NODA` d'un nœud de béton relié au câble contient, en plus de la réaction
  d'appui, les efforts des relations du câble sur ce nœud (multiplicateurs de
  Lagrange des liaisons, comme pour toute liaison cinématique de code_aster) :
  ce n'est pas la réaction d'appui seule quand un ancrage ou un nœud du câble est
  rattaché à un nœud d'appui.
- Entre deux nœuds d'une poutre courbe, `EFGE_ELNO` ignore les efforts que le
  câble apporte à l'intérieur de l'élément (ils sont transmis aux nœuds) : les
  efforts internes aux nœuds extrêmes et au nœud milieu ne sont exacts que si
  les nœuds du câble font face aux nœuds extrêmes.
- Le câble est supposé dans l'emprise des poutres : un nœud qui ne se projette
  sur aucun axe arrête le calcul (`MODELISA5_82`).
- La déformation d'effort tranchant et le gauchissement ne sont pas transmis
  au bras rigide.

# Pertes différées couplées par calcul pas à pas

Une fois les câbles mis en tension, le calcul se poursuit par
`STAT_NON_LINE` dans le temps. Les pertes ne sont pas estimées à part : elles
résultent de l'équilibre de la structure, chaque câble adhérent suivant la
déformation des fibres de béton qui l'entourent.

- **Fluage et retrait** du béton : loi `BETON_FLUA_VIEIL` des fibres de
  `POU_D_EM` (`doc/fluage_vieillissant.md`).
- **Relaxation** des câbles : loi `RELAX_EC2` des éléments `BARRE`
  (`doc/relax_ec2.md`). La mise en tension se fait en `ELAS` ; la relaxation
  démarre au calcul différé, son horloge partant de la mise en tension.
- **Interaction** : la perte par fluage diminue la relaxation, la
  relaxation diminue la contrainte du béton et donc le fluage, comme le
  demande l'EN 1992-1-1 (5.10.6) ; aucun coefficient de couplage forfaitaire
  n'intervient.

```python
RES = CALC_PRECONT(
    MODELE=MO, CHAM_MATER=CHMAT, CARA_ELEM=CARA,
    COMPORTEMENT=(_F(RELATION="MULTIFIBRE", GROUP_MA="TABLIER"),
                  _F(RELATION="ELAS", GROUP_MA="CABLES")),
    EXCIT=_F(CHARGE=CL), CABLE_BP=CABS, INCREMENT=_F(LIST_INST=LINST),
)
CM = AFFE_CHAR_MECA(MODELE=MO, RELA_CINE_BP=[_F(CABLE_BP=c, SIGM_BPEL="NON",
                                                RELA_CINE="OUI") for c in CABS])
RES = STAT_NON_LINE(
    reuse=RES, ETAT_INIT=_F(EVOL_NOLI=RES),
    MODELE=MO, CHAM_MATER=CHMAT, CARA_ELEM=CARA,
    EXCIT=(_F(CHARGE=CL), _F(CHARGE=CM)),
    COMPORTEMENT=(_F(RELATION="MULTIFIBRE", GROUP_MA="TABLIER"),
                  _F(RELATION="RELAX_EC2", GROUP_MA="CABLES")),
    INCREMENT=_F(LIST_INST=LT),   # pas croissant en échelle logarithmique
)
```

Les instants sont l'âge du béton, en jours (`COEF_TEMPS` de `RELAX_EC2` à
24). Le pas de mise en tension doit rester court devant les temps de retard
du béton (de l'ordre de 1e-3 jour), sans être trop court pour la
recherche des instants (précision relative de 1e-6).

# Maillage du câble à partir de son tracé : DEFI_MAILLAGE_CABLE

`DEFI_MAILLAGE_CABLE` construit le maillage `SEG2` d'un câble à partir du
tracé de `CALC_PRECONT_BARRE` : excentricités `EY`, `EZ` données en des
abscisses du chemin de poutres, dans les axes locaux des éléments, et
interpolées par les mêmes cubiques (pentes `PENTE_Y`, `PENTE_Z` facultatives).
Le maillage produit est ensuite superposé à celui des poutres par
`ASSE_MAILLAGE`, puis passé à `DEFI_CABLE_BP`. Le calcul est fait en Fortran
(`op0085`).

```python
MC1 = DEFI_MAILLAGE_CABLE(
    MODELE=MO0, CARA_ELEM=CARA0, GROUP_NO="CHEMIN",
    TRACE=(
        _F(ABSC=0.0, EZ=0.0, PENTE_Z=-0.1),
        _F(ABSC=10.0, EZ=-0.5),
        _F(ABSC=20.0, EZ=0.0),
    ),
    NB_SUBD=2, GROUP_MA_CABLE="CAB1", GROUP_NO_ANCRAGE=("ANC1", "ANC2"),
)
MA2 = ASSE_MAILLAGE(MAILLAGE_1=MA, MAILLAGE_2=MC1, OPERATION="SUPERPOSE")
```

- `GROUP_NO` : nœuds du chemin, ordonnés de l'ancrage 1 à l'ancrage 2 ;
  `MODELE` et `CARA_ELEM` portent les axes locaux des poutres (`VECT_Y`,
  `ANGL_VRIL`).
- Nœuds du câble : aux nœuds du chemin, aux points du tracé et en
  `NB_SUBD` parts égales de chaque élément.
- À un nœud intérieur où le chemin forme un angle, la position est la
  moyenne des positions obtenues avec les axes des deux éléments.
- `GROUP_NO_ANCRAGE` reçoit le premier et le dernier nœud du câble.

## Axes d'un élément décrit à l'envers

Les excentricités sont données dans les axes du chemin. Pour un élément
décrit à l'envers, l'axe x du chemin est l'opposé de celui de l'élément :
les axes du chemin s'obtiennent en tournant ceux de l'élément de π autour
de z (y opposé) ou autour de y (z opposé). La rotation retenue est celle qui
garde y le plus proche de l'axe y du chemin dans l'élément précédent, ou
dans le premier élément décrit à l'endroit ; à défaut, la rotation autour de
z. `CALC_PRECONT_BARRE` applique la même règle, si bien qu'un même tracé
donne le même câble par les deux voies, y compris avec `VECT_Y` ou
`ANGL_VRIL`.

## Limites

- Poutres droites à deux nœuds et arcs `POU_COURBE` ; sur un arc, la position est
  X(s) + ey y(s) + ez z(s), dans les axes locaux de l'arc au point.
- Un seul câble par appel ; les câbles sont superposés un à un par
  `ASSE_MAILLAGE`.

# Prétension : CALC_PRETENSION

Un toron prétendu est adhérent dès le coulage : au relâchement, sa force
passe au béton par adhérence sur la longueur de transmission, et le
raccourcissement élastique de la pièce réduit d'elle-même la tension du
toron. La modélisation est celle des câbles adhérents ci-dessus :

1. `DEFI_MAILLAGE_CABLE` maille le toron à son excentricité ;
2. `CALC_PRETENSION` (Fortran, `op0087`) calcule la tension du toron au
   relâchement, avant raccourcissement : table (`ABSC_CURV`, `N`) aux nœuds
   du toron ;
3. `DEFI_CABLE_BP` reçoit cette table par `MODI_CABLE_RUPT` ;
4. le relâchement est l'équilibre de la pièce avec le toron adhérent et sa
   contrainte initiale : `AFFE_CHAR_MECA(RELA_CINE_BP=_F(CABLE_BP=…,
   SIGM_BPEL="OUI", RELA_CINE="OUI"))` dans `STAT_NON_LINE`.

```python
TT = CALC_PRETENSION(
    MAILLAGE=MA2, GROUP_MA="T1", GROUP_NO_ANCRAGE=("T1_1", "T1_2"),
    TENSION=202.5e3, LONG_GAINE=(1.0, 0.5),
    EC2=_F(DIAMETRE=0.0157, SECTION=150.0e-6, FCTD=1.352e6,
           TYPE_ARMATURE="TORON", RELACHEMENT="BRUSQUE", ADHERENCE="BONNE"),
    VALEUR="SUPERIEURE", LOI="LINEAIRE",
)
CAB = DEFI_CABLE_BP(
    MODELE=MO, CHAM_MATER=CHMAT, CARA_ELEM=CARA, GROUP_MA_BETON="POUTRE",
    MODI_CABLE_RUPT=_F(GROUP_MA="T1", GROUP_NO_ANCRAGE=("T1_1", "T1_2"), TENSION=TT),
    TYPE_ANCRAGE=("ACTIF", "ACTIF"),
)
CB = AFFE_CHAR_MECA(MODELE=MO, RELA_CINE_BP=_F(CABLE_BP=CAB, SIGM_BPEL="OUI", RELA_CINE="OUI"))
RES = STAT_NON_LINE(
    MODELE=MO, CHAM_MATER=CHMAT, CARA_ELEM=CARA,
    EXCIT=(_F(CHARGE=CL), _F(CHARGE=CB)),
    COMPORTEMENT=_F(RELATION="ELAS", TOUT="OUI"),
    INCREMENT=_F(LIST_INST=LI), CONVERGENCE=_F(RESI_GLOB_MAXI=1.0e-3),
)
```

## Tension au relâchement

- `TENSION` : force P0 du toron avant relâchement (σpm0 Ap, pertes sur banc
  déduites).
- `LONG_GAINE` : longueurs gainées (non adhérentes) à chaque extrémité ; la
  transmission commence à leur fin.
- Longueur de transmission : donnée (`LONG_TRANSMISSION`) ou calculée selon
  l'EN 1992-1-1, 8.10.2.2 (`EC2`) :
  lpt = α1 α2 φ σpm0 / fbpt, fbpt = ηp1 η1 fctd(t), σpm0 = P0/Ap ;
  α1 = 1 (relâchement progressif) ou 1,25 (brusque) ; α2 = 0,19 et
  ηp1 = 3,2 (torons de 3 et 7 fils) ou α2 = 0,25 et ηp1 = 2,7 (fils
  crantés) ; η1 = 1 (bonne adhérence) ou 0,7. `FCTD` est la résistance de
  calcul en traction du béton au relâchement.
- `VALEUR` : valeur moyenne, ou valeurs de calcul lpt1 = 0,8 lpt et
  lpt2 = 1,2 lpt (8.10.2.2 (3)).
- `LOI` : croissance linéaire de la tension sur lpt (8.10.2.2 (2)) ou
  parabolique, 2u − u² avec u = s/lpt.
- N(s) = P0 min(g(s − lg1), g(L − lg2 − s)) : les deux extrémités sont
  traitées, y compris quand leurs zones de transmission se recouvrent.

La table range les nœuds depuis `GROUP_NO_ANCRAGE(1)` le long de la chaîne
de mailles, avec l'abscisse de `DEFI_CABLE_BP` (somme des cordes).

## Points d'emploi

- `DEFI_CABLE_BP` doit recevoir `TYPE_ANCRAGE=("ACTIF", "ACTIF")` : avec
  deux ancrages passifs, il traite le câble comme une armature passive et
  annule sa tension.
- La tension de chaque maille du toron est la moyenne de ses deux nœuds :
  placer des nœuds en fin de gaine et en fin de transmission (points du
  tracé de `DEFI_MAILLAGE_CABLE`) rend la loi linéaire exacte.
- Sans autre chargement que le relâchement, le résidu relatif de
  `STAT_NON_LINE` n'est pas défini : employer `RESI_GLOB_MAXI`.
- La suite (fluage, retrait, relaxation) se calcule comme pour les câbles
  adhérents, par `STAT_NON_LINE` à partir de l'état relâché.

## Limites

- La tension sur banc (relaxation avant relâchement, perte thermique de
  cure) est à déduire de `TENSION`.
- La longueur d'ancrage lbpd (8.10.2.3) pour la vérification aux états
  limites ultimes n'est pas calculée.
