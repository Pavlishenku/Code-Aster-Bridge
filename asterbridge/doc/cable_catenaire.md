# Élément de câble caténaire exact (`CABLE_CATENAIRE`)

La modélisation `CABLE_CATENAIRE` (élément `MECA_CABLE_CATE`, routine
`te0058`) représente une portée entière de câble par un seul élément à deux
nœuds : une chaînette élastique exacte (Irvine, *Cable Structures*, 1981).
Un hauban ou un tronçon de câble porteur entre deux suspentes n'a donc plus
besoin d'être maillé finement, et sa flèche, sa raideur de corde et sa
raideur hors plan sont exactes, quelle que soit la tension.

## Formulation

Pour une portée de longueur à vide L0, de rigidité axiale EA = E A et de
poids w = ρ A |g| par unité de longueur à vide, g étant la pesanteur du
matériau :

- e_z = −g / |g| est la verticale ascendante ; la corde d = x2 − x1 se
  décompose en une projection horizontale l e_h et une dénivelée
  dz = d · e_z ;
- la chaînette qui franchit (l, dz) donne la tension horizontale H et la
  composante verticale V1 à l'extrémité 1, avec V2 = V1 + w L0 ;
- les forces du câble sur ses nœuds sont f1 = H e_h + V1 e_z et
  f2 = −(H e_h + V2 e_z) ; les forces internes sont −f1, −f2 ;
- la matrice tangente est K = [[k, −k], [−k, k]] avec
  k = K_hh e_h e_h + K_hz (e_h e_z + e_z e_h) + K_zz e_z e_z + (H / l) e_t e_t,
  où (K_hh, K_hz, K_zz) est l'inverse de la souplesse ∂(l, dz)/∂(H, V1)
  de la chaînette et e_t = e_h × e_z. Le dernier terme est la raideur
  exacte hors du plan (pendule).

La longueur à vide L0 est celle de la chaînette qui passe par les deux
nœuds du maillage sous la tension horizontale `N_INIT` : le maillage est la
forme trouvée, par exemple par `CALC_FORME_CABLE`.

Les projections et la souplesse sont écrites sans différence de termes
voisins : Q = (V0² + V1² + H²)/(T0 T1 + V0 V1) quand V garde son signe,
log1p du rapport des arguments des asinh, différence des cosinus directeurs
sous forme close. Elles restent exactes quand H tend vers 0 (écart au plus
3e-12 contre un calcul à 50 chiffres pour H de 1e5 à 1e-9 N et V de 5e4 N),
alors que les formes directes perdaient 20 % sur la projection horizontale
dès H = 1e-3 N.

### Corde verticale (suspente)

Quand la corde est parallèle à la pesanteur (l ≤ 1e-10 |d|) :

- H = 0 et la dénivelée donne V1 en forme close,
  dz = (V1 L0 + w L0²/2)/EA + signe(dz) L0 ;
- le câble doit rester tendu (V ne s'annule pas sur la portée), sinon
  l'élément refuse l'état et `STAT_NON_LINE` redécoupe le pas ;
- les deux directions horizontales ont la raideur
  K_hh = 1/[ln(T_haut/T_bas)/w + L0/EA], limite du terme de pendule H/l ;
  la raideur verticale est EA/L0 ;
- dans le maillage, `N_INIT` est la tension à l'extrémité basse T_b et
  L0 = 2 L/(a + √(a² + 2 w L/EA)), a = 1 + T_b/EA, racine de
  L = L0 + (T_b L0 + w L0²/2)/EA.

Une corde presque verticale suit le cas général, sans perte de précision.

### Charge répartie (`FORCE_POUTRE` suiveuse)

Une force répartie q(s), par unité de longueur à vide, de composantes
globales FX, FY, FZ, entre dans l'équation de la caténaire : le câble porte
p(s) = −w e_z + q(s), et la solution reste exacte, sans découpage de la
portée.

- **Formulation en forces** (Ai, Nishioka et Okumura, JSCE 260, 1977) : la
  tension vaut N(s) = N0 − P(s), P(s) = ∫₀ˢ p, et la corde se ferme par
  d = ∫₀^L0 [N/|N| + N/EA] ds ; la souplesse
  Q = ∫₀^L0 [I/EA + (I − n nᵀ)/|N|] ds est symétrique et la raideur vaut
  K = Q⁻¹. Les efforts aux nœuds sont −N0 et N0 − P(L0).
- **Charge uniforme** (valeurs réelles, ou fonctions constantes sur la
  portée) : p est uniforme, et la caténaire d'Irvine s'applique dans le plan
  de la corde et de p, avec e_z' = −p/|p| et w' = |p| : forme close.
- **Charge donnée par des fonctions** : elle dépend de la position
  courante, p = p(s, x(s), N(s)), et se résout par la méthode de tir décrite
  plus bas (paragraphe « Méthode de tir »), sur 1, 2, 4… 64 panneaux de
  Gauss-Legendre à 8 points, jusqu'à ce que N0 soit stable à 1e-12 près.
- **Mise en œuvre dans code_aster** : les efforts internes (`FULL_MECA`)
  restent ceux du poids seul, f_w. Le second membre de la charge suiveuse
  (`CHAR_MECA_SR1D1D`, `SF1D1D`) vaut F = f_w − f_(w+q) à la géométrie
  courante, de sorte que le résidu f_w − F soit f_(w+q) ; sa matrice
  (`RIGI_MECA_SR1D1D`, `SF1D1D`, ajoutées au catalogue) vaut
  K_(w+q) − K_w. La convergence de Newton reste quadratique.
- **Multiplicateur `FONC_MULT`** : code_aster multiplie après coup le second
  membre et la matrice de la charge par λ, valeur de `FONC_MULT` à l'instant
  courant. La caténaire n'étant pas linéaire en la charge, λ est transmis à
  l'élément (paramètre `PCOEFFR` des options `CHAR_MECA_S*1D1D` et
  `RIGI_MECA_S*1D1D`, renseigné par `vecgme` et `mecgme`) ; l'élément calcule
  la caténaire sous λ q et rend (f_w − f_(w+λq))/λ et (K_(w+λq) − K_w)/λ,
  exacts une fois multipliés par λ (nuls pour λ = 0).
- **Paramètres des fonctions** : ceux des poutres de code_aster (`te0161`),
  évalués à la géométrie courante :
  - X, Y, Z : position courante x(s) du point d'abscisse à vide s ;
  - DX, DY, DZ : corde courante de l'élément ;
  - VITE_X… et ACCE_X… : vitesse et accélération interpolées linéairement
    entre les nœuds (nulles en statique) ;
  - INST.
- **Repère local** (N, VY, VZ) : repère de la corde du maillage, x le long
  de la corde, y = e_z × x horizontal, z = x × y (e_z opposé à la pesanteur
  du matériau) ; pour une corde verticale, y est l'axe global Y (ou X si la
  corde est selon Y) rendu orthogonal à x. Les composantes sont converties
  une fois pour toutes en composantes globales : la charge reste fixe dans
  l'espace.
- **Moments** : un câble n'a pas de raideur de flexion ni de torsion, un
  moment réparti (MX, MY, MZ…) ne peut pas y être équilibré : il est refusé
  (`CABLECATE_6`).

### Vent suiveur (`TYPE_CHARGE='VENT'`)

Les fonctions FX, FY, FZ de `AFFE_CHAR_MECA_F` donnent la force f d'un vent
normal au câble, par unité de longueur à vide. Sur la tangente courante
t = N/|N|, seule la composante normale agit, comme pour les poutres
(`te0161`) : q = (|f_n|/|f|) f_n, f_n = f − (f·t) t, soit une pression en
sin²θ, θ l'angle du vent et du câble. La charge dépend de la forme cherchée, par la tangente.

- **Composantes** : globales seulement (le vent et le repère local ne se
  distinguent pas dans `FORCE_POUTRE`). Le multiplicateur `FONC_MULT` est
  transmis à l'élément comme pour les autres charges.
- **Vent de `AFFE_CHAR_MECA`** (valeurs réelles) : il porte des fonctions de
  la vitesse du vent, propres aux poutres ; il n'est pas accepté.

### Tangente en dynamique

Dans un schéma implicite, la vitesse et l'accélération dépendent du
déplacement : δv = γ/(β Δt) δu, δa = δu/(β Δt²) pour Newmark. La matrice de la
charge (`RIGI_MECA_SF1D1D`) contient donc −∂q/∂v γ/(β Δt) − ∂q/∂a /(β Δt²),
avec les termes de position et de corde ; Newton converge quadratiquement.
Les dérivées des fonctions sont calculées par différences centrées. Sont
concernés `CABLE_CATENAIRE` et `CABLE`. Le vent donné par un `EVOL_CHAR`
(vitesse relative) et les poutres `POU_D_T_GD` n'ont pas ces termes.

### Méthode de tir

Pour une charge donnée par des fonctions (vent ou non), l'état (N, x) obéit
à N′ = −p(s, x, N), x′ = g(N) = N/|N| + N/EA, depuis l'extrémité 1 :
x(0) = x1 (position courante), N(0) = N0 inconnue.

- **Collocation par panneau** : sur chaque panneau de Gauss-Legendre (8
  points, demi-longueur h), les états aux points vérifient
  N_k = N_a − h Σ_i a_ki p_i et x_k = x_a + h Σ_i a_ki g_i, a_ki l'intégrale
  de la base de Lagrange ; ils s'obtiennent par point fixe, l'état de fin de
  panneau par la règle de Gauss.
- **Sensibilités exactes** par rapport à N0 et à x1 : le système linéarisé
  du panneau (48 inconnues) fait intervenir J_N = ∂p/∂N (dérivée analytique
  du vent) et J_x = ∂p/∂x (différences centrées des fonctions, pas
  1e-6·max(1, |x|)) ; il donne B = ∂x(L0)/∂N0, C = ∂x(L0)/∂x1, et les
  sensibilités A, E de la tension finale.
- **Newton** sur N0 (avec recherche linéaire) pour fermer la corde
  x(L0) = x1 + d, puis **dédoublement** des panneaux (1, 2, 4… 64) jusqu'à ce
  que N0 soit stable à 1e-12 près.
- **Raideur** : [[B⁻¹C, −B⁻¹], [E − A B⁻¹C, A B⁻¹]], non symétrique quand la
  charge dépend de la position ou de la tangente. Les matrices de charge
  `RIGI_MECA_S*1D1D` sont stockées non symétriques (`PMATUNS`), et
  `STAT_NON_LINE` résout alors en non symétrique. Les différences finies de
  J_x n'affectent que la vitesse de convergence de Newton, pas la solution.

## Utilisation

```python
MO = AFFE_MODELE(
    MAILLAGE=MA,
    AFFE=_F(GROUP_MA="HAUBANS", PHENOMENE="MECANIQUE", MODELISATION="CABLE_CATENAIRE"),
)
ACIER = DEFI_MATERIAU(
    ELAS=_F(E=1.95e11, NU=0.3, RHO=7850.0),
    CABLE=_F(PESA_X=0.0, PESA_Y=0.0, PESA_Z=-9.81),   # pesanteur de l'élément
)
CARA = AFFE_CARA_ELEM(
    MODELE=MO,
    CABLE=_F(GROUP_MA="HAUBANS", SECTION=0.01, N_INIT=1.0e6),   # N_INIT : tension horizontale
)
RESU = STAT_NON_LINE(
    ...,
    COMPORTEMENT=_F(GROUP_MA="HAUBANS", RELATION="CABLE", DEFORMATION="GROT_GDEP"),
)
```

- **Poids propre** : il fait partie de l'élément. Le chargement
  `PESANTEUR` ne s'applique pas à ces mailles : appliqué sur tout le modèle,
  il arrête le calcul (`CALCUL_37`) ; il faut le restreindre aux autres
  groupes (`GROUP_MA`). Le poids ne peut donc pas être compté deux fois.
  Les charges thermiques ne s'appliquent pas non plus.
- **Charge répartie** : `FORCE_POUTRE` (FX, FY, FZ en repère global, ou N,
  VY, VZ dans le repère de la corde), en charge suiveuse uniquement :

  ```python
  VENT = AFFE_CHAR_MECA(MODELE=MO, FORCE_POUTRE=_F(GROUP_MA="HAUBANS", FY=500.0))
  RESU = STAT_NON_LINE(..., EXCIT=(..., _F(CHARGE=VENT, TYPE_CHARGE="SUIV")), ...)
  ```

  Une charge variable dans le temps s'écrit de préférence par une fonction
  de `INST` (`AFFE_CHAR_MECA_F`) ou par `FONC_MULT` : elle est exacte à
  chaque pas dans les deux cas. La forme morte
  (`TYPE_CHARGE='FIXE_CSTE'`, `MECA_STATIQUE`) est refusée (`CABLECATE_5`).
- **Vent suiveur** : `TYPE_CHARGE='VENT'` dans `AFFE_CHAR_MECA_F`, force
  d'un vent normal au câble :

  ```python
  FV = FORMULE(VALE="500.0+0.0*X", NOM_PARA="X")
  VENT = AFFE_CHAR_MECA_F(
      MODELE=MO, FORCE_POUTRE=_F(GROUP_MA="HAUBANS", TYPE_CHARGE="VENT", FY=FV)
  )
  RESU = STAT_NON_LINE(..., EXCIT=(..., _F(CHARGE=VENT, TYPE_CHARGE="SUIV")), ...)
  ```
- **Résultats** : `SIEF_ELGA` (un point) donne N = (T1 + T2) / 2, moyenne
  des tensions d'extrémité ; la variable interne V1 est la tension
  horizontale H. `REAC_NODA` et `FORC_NODA` sont disponibles. Sous une
  charge `FORCE_POUTRE`, `SIEF_ELGA`, V1 et `FORC_NODA` restent ceux du
  poids seul ; `REAC_NODA` inclut la charge et donne les efforts exacts aux
  appuis. La tension et la forme exactes le long du câble, charge comprise,
  sont données par `POST_CABLE` (ci-dessous).
- **Une seule charge répartie par élément** : chaque chargement donne au
  calcul l'écart entre la caténaire pesante et la caténaire sous cette seule
  charge ; ces écarts ne s'ajoutent pas, la caténaire n'étant pas linéaire en
  la charge. Les charges réparties d'un même élément se regroupent donc dans
  un seul chargement, sous une seule occurrence de `FORCE_POUTRE` (dans une
  même commande, la dernière occurrence qui porte sur une maille l'emporte).
  `POST_CABLE` refuse un résultat qui en porte plusieurs (`CABLECATE_11`).
- **Modes propres** : `RIGI_GEOM` (comme pour l'élément `CABLE`) est la
  matrice tangente complète au déplacement donné ; `CALC_MODES_CABLE`
  s'utilise donc avec `GROUP_MA_GEOM` sur ces mailles. La masse est celle de
  l'élément `CABLE` (ρ A, longueur du maillage).

## Post-traitement : `POST_CABLE`

```python
TAB = POST_CABLE(RESULTAT=RESU, GROUP_MA="HAUBANS", NUME_ORDRE=1, NB_POINT=11)
```

Pour chaque numéro d'ordre (tous par défaut) et chaque élément du groupe,
`POST_CABLE` reconstruit la caténaire exacte de l'élément à sa corde
courante (champ `DEPL`), sous son poids et sa charge `FORCE_POUTRE`, avec
la formulation de l'élément : forme close pour une charge uniforme,
formulation en forces sinon, méthode de tir pour le vent ; le multiplicateur
`FONC_MULT` est appliqué à la charge. Le matériau, les caractéristiques et les chargements sont relus
dans le résultat. La table donne, en `NB_POINT` points répartis
régulièrement sur la longueur à vide (11 par défaut) :

| Colonne | Contenu |
|---|---|
| `NUME_ORDRE`, `NUME_MAILLE`, `POINT`, `INST` | repérage |
| `ABSC` | abscisse curviligne à vide s, de 0 à L0 depuis le premier nœud |
| `COOR_X`, `COOR_Y`, `COOR_Z` | position courante du point |
| `N`, `N_X`, `N_Y`, `N_Z` | tension et vecteur tension N(s), force de la partie au-delà de s sur la partie en deçà |
| `H` | composante horizontale de la tension (normale à e_z = −g/\|g\|) |
| `FLECHE` | descente du câble sous la corde, à la même abscisse horizontale (nulle pour une corde verticale) |
| `DEPORT` | écart hors du plan vertical de la corde, selon y = e_z × d/\|d\| |

## Limites

- Câble élastique linéaire, sans compression ; une suspente verticale
  détendue est refusée.
- La longueur à vide est fixée par le maillage et `N_INIT` ; un réglage
  ultérieur passe par le déplacement des ancrages.
- Charge répartie : forces seulement ; une seule charge répartie par
  élément ; le repère local reste celui de la corde du maillage ; VITE_* et
  ACCE_* demandent la dynamique (code_aster les refuse en statique,
  `CHARGES9_6`) ; `SIEF_ELGA` et V1 sans la charge répartie
  (`POST_CABLE` donne la tension exacte). Les charges ponctuelles en travée
  passent par un nœud.
- Vent : composantes globales seulement ; vent de `AFFE_CHAR_MECA` (valeurs
  réelles, fonctions de la vitesse) refusé.
