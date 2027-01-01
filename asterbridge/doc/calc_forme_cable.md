# CALC_FORME_CABLE

Recherche de forme d'un câble porteur de pont suspendu par la méthode des
longueurs à vide : funiculaire des efforts de suspentes et du poids propre,
chaque tronçon entre deux points de suspente étant une chaînette élastique.

## Principe

- x est l'axe du pont (abscisses croissantes de gauche à droite), z vers le
  haut. Le câble est plan (points (x, z)) ou spatial (points (x, y, z)).
- Chaînette élastique (Irvine, *Cable Structures*, 1981) : poids `w` par
  unité de longueur **à vide**, rigidité `EA`, loi de Hooke sur la longueur à
  vide. Dans un tronçon, la composante horizontale de la tension est un
  vecteur constant (Hx, Hy), de norme H ; le tronçon est une chaînette dans
  le plan vertical de ce vecteur. Sa projection horizontale entre les
  abscisses imposées est (x_fin − x_début) H / Hx.
- Une suspente porte la charge verticale P selon son axe d (du point
  d'attache vers le pied, d_z < 0) : elle applique au câble
  F = P d / (−d_z), et la tension saute de −F (la composante verticale de
  +P, la composante horizontale de −F_h). Une suspente verticale conserve
  la tension horizontale ; une suspente inclinée la modifie et dévie le
  câble hors de son plan.
- Poids propre des suspentes (`POIDS_LINEIQUE` de `SUSPENTE`, w_s par unité
  de longueur à vide, avec le pied et `RIGI_AXIALE`) : la suspente est une
  barre droite dont la tension croît du pied vers le câble de la part axiale
  w_a = w_s (−d_z) / l de son poids. Depuis la tension au pied
  T_p = P l / (−d_z), la loi de Hooke sur la longueur à vide donne
  l = L0 + (T_p L0 + w_a L0² / 2) / EA, soit
  L0 = 2 l / (a + √(a² + 2 w_a l / EA)), a = 1 + T_p / EA, et la tension au
  point d'attache T_p + w_a L0. Du poids W = w_s L0, la part axiale passe au
  câble avec la tension, la part transversale se partage par moitié entre le
  point d'attache et le pied (charge uniforme sur la corde) : le câble reçoit
  la force du pied, la part axiale et la moitié de la part transversale de
  W. Pour une suspente verticale, tout le poids va au câble. La longueur de
  la suspente dépend de la forme : le poids est mis à jour à chaque
  itération de Newton. L'allongement dû à la flèche propre d'une suspente
  inclinée est négligé.
- Pour (Hx, Hy, V0) donnés à l'ancrage gauche, le câble est construit tronçon
  par tronçon : la longueur à vide de chaque tronçon est celle dont la
  projection horizontale est la longueur voulue (Newton sécurisé).
- Les inconnues sont fermées par y et z de l'ancrage droit et, au choix :
  - la flèche `FLECHE` sous la corde à l'abscisse `ABSC_FLECHE` ;
  - la tension horizontale `TENSION_H` (norme H du premier tronçon).
- Résolution par Newton amorti (jacobien par différences finies), à partir
  du funiculaire plan sans poids propre dans le plan de la corde des
  ancrages. Critère : résidu ≤ `PRECISION` × portée.
- Câbles de retenue (`RETENUE`) sur selles glissantes au sommet des pylônes
  (`POINT_GAUCHE`, `POINT_DROIT`) : chaînette élastique dans le plan vertical
  de la selle à l'ancrage, de même tension que le câble porteur à la selle.
  La résultante des deux câbles sur chaque selle est la charge transmise au
  pylône.
- Travées de rive : une `RETENUE` peut porter des suspentes verticales
  (`ABSC`, `CHARGE`, `COTE_PIED`, avec la rigidité et le poids de
  `SUSPENTE`) et une selle `FIXE`. Le câble de rive est alors un polygone de
  chaînettes élastiques dans le plan vertical de la selle à l'ancrage ; sa
  tension (H, V) à son extrémité gauche est fermée par la cote de l'autre
  extrémité et :
  - selle `GLISSANTE` (défaut) : tension égale à celle du câble porteur à la
    selle ;
  - selle `FIXE` : flèche `FLECHE` sous la corde à `ABSC_FLECHE`, ou tension
    horizontale `TENSION_H` ; la différence des tensions des deux travées va
    au pylône par la selle.
  Toutes les travées sont ainsi calculées dans un même appel. La forme du
  câble porteur ne dépend pas des travées de rive (selle glissante : la rive
  prend la tension du porteur ; selle fixe : travées indépendantes), sauf
  si les pylônes sont souples.
- Souplesse des pylônes (`SOUPLESSE_PYLONE` d'une `RETENUE` : souplesse
  diagonale C du sommet du pylône, déplacement par unité de force, en
  (x, z) ou (x, y, z), 0 pour une direction rigide) : `POINT_GAUCHE` et
  `POINT_DROIT` sont alors les selles sous effort nul des câbles, et la
  selle se déplace de d = C f, f résultante des câbles sur la selle. Les
  déplacements vérifient d − C f(d) = 0, résolu par Newton amorti (jacobien
  par différences finies) autour du calcul de toutes les travées avec les
  selles déplacées. Les abscisses des suspentes restent celles données. Le
  déplacement d est celui que le pylône prend sous les câbles : la position
  de la selle au montage s'en déduit.

## Syntaxe

```python
TAB = CALC_FORME_CABLE(
    POINT_GAUCHE=(0.0, 0.0),        # ancrages (x, z), ou (x, y, z) en spatial
    POINT_DROIT=(100.0, 10.0),
    RIGI_AXIALE=2.0e9,              # EA du câble (N)
    POIDS_LINEIQUE=1.0e4,           # N/m de longueur à vide (défaut 0)
    SUSPENTE=_F(
        ABSC=(10.0, 20.0, 30.0),    # abscisses strictement croissantes
        CHARGE=(1.0e5,),            # une valeur ou une par suspente (N)
        COTE_PIED=(-20.0, -20.0, -20.0),  # facultatif : suspentes verticales
        # ou POINT_PIED=(x1, z1, x2, z2, ...) : suspentes inclinées,
        #    (x1, y1, z1, ...) en spatial
        RIGI_AXIALE=1.0e8,          # EA des suspentes, avec COTE_PIED ou POINT_PIED
        POIDS_LINEIQUE=500.0,       # facultatif : poids des suspentes (N/m à vide)
    ),
    RETENUE=(                       # facultatif
        _F(COTE="GAUCHE", POINT_ANCRAGE=(-30.0, -20.0)),   # selle glissante
        _F(COTE="DROIT", POINT_ANCRAGE=(130.0, -10.0),
           RIGI_AXIALE=2.0e9, POIDS_LINEIQUE=1.0e4,  # défaut : ceux du câble
           SELLE="FIXE",            # ou "GLISSANTE" (défaut)
           ABSC=(110.0, 120.0),     # suspentes de rive, verticales
           CHARGE=5.0e4, COTE_PIED=(-20.0, -20.0),
           FLECHE=3.0, ABSC_FLECHE=115.0,   # ou TENSION_H=... (selle fixe)
           SOUPLESSE_PYLONE=(1.0e-7, 2.0e-8)),  # facultatif : (x, z) en m/N
    ),
    FLECHE=12.0, ABSC_FLECHE=50.0,  # ou TENSION_H=...
    PRECISION=1.0e-10, ITER_MAXI=50,
)
```

Le point de flèche est ajouté comme noeud sans charge s'il ne correspond pas
à une suspente.

## Table produite

Une ligne par tronçon de câble (`ENTITE='CABLE'`, `NUMERO` de gauche à
droite) : `X_DEBUT`, `Z_DEBUT`, `X_FIN`, `Z_FIN`, tension horizontale `H`, composantes
verticales `V_DEBUT` et `V_FIN` de la tension (négatives là où le câble
descend vers la droite), tensions `T_DEBUT` et `T_FIN`, longueur de la corde
`LONG_CORDE` et longueur à vide `LONG_VIDE`.

Avec `COTE_PIED` ou `POINT_PIED`, une ligne par suspente
(`ENTITE='SUSPENTE'`) : point d'attache `X_DEBUT`, `Z_DEBUT`, pied `X_FIN`,
`Z_FIN`, tension au point d'attache `T_DEBUT` et au pied `T_FIN`
(P |d| / (−d_z) ; égales sans poids propre), longueur `LONG_CORDE` et
longueur à vide `LONG_VIDE` (l / (1 + T/EA) sans poids propre).

En spatial, les lignes portent aussi `Y_DEBUT`, `Y_FIN` et, pour les tronçons
et les retenues, les composantes `HX`, `HY` de la tension horizontale ; les
selles portent `FORCE_Y`.

Avec `RETENUE` :
- une ligne par câble de retenue sans suspente à selle glissante
  (`ENTITE='RETENUE'`, `NUMERO` 1 à gauche, 2 à droite), avec les mêmes
  colonnes qu'un tronçon, de gauche à droite ;
- pour une travée de rive à suspentes ou à selle fixe, une ligne par tronçon
  (`ENTITE='RIVE_G'` ou `'RIVE_D'`, `NUMERO` de gauche à droite) avec les
  colonnes d'un tronçon du porteur, et une ligne par suspente à pied
  (`ENTITE='SUSP_G'` ou `'SUSP_D'`) avec les colonnes des suspentes ;
- une ligne par selle (`ENTITE='SELLE'`) : position `X_DEBUT`, `Z_DEBUT` et
  résultante des forces des câbles sur la selle `FORCE_X`, `FORCE_Z` ; avec
  `SOUPLESSE_PYLONE`, la position est celle de la selle déplacée et les
  colonnes `DX`, `DZ` (`DY` en spatial) donnent son déplacement.

## Limites

- Abscisses des points d'attache imposées selon x (axe du pont) ; ancrages
  fixes.
- Suspente inclinée pesante : l'allongement dû à sa flèche propre est
  négligé ; la moitié de la part transversale de son poids, reprise au pied,
  n'est pas reportée au tablier (`CHARGE` reste la charge au pied).
- Suspentes de rive verticales seulement ; selles glissantes sans
  frottement ou fixes (pas de frottement limité).
- Souplesse des pylônes : diagonale, au sommet seulement (pas de couplage
  entre directions ni entre les deux pylônes) ; les abscisses des suspentes
  ne suivent pas les selles. La souplesse du tablier n'est pas prise en
  compte : elle se traite par `CALC_REGLAGE` sur le modèle complet.
