# CALC_TRAFIC

Effets extrêmes de charges de trafic placées sur des lignes d'influence.

## Principe

Une ligne d'influence est une fonction réelle de l'abscisse le long du tablier
(interpolation linéaire, comme celles que produit `RECU_FONCTION` à partir de
`CALC_LIGNE_INFL`), nulle hors de son intervalle de définition. Elle est
donnée par `FONCTION`, ou par une colonne de table (`TABLE`, `NOM_PARA`,
abscisses dans la colonne `ABSC`) : c'est la forme que produit
`CALC_LIGNE_INFL` avec `EFFET` (lignes exactes par Müller-Breslau). Une table
peut porter une discontinuité (abscisse répétée, valeur avant puis après) ;
un essieu posé sur la discontinuité prend la valeur la plus défavorable des
deux, ce qui correspond à la charge placée juste avant ou juste après la
section.

Pour chaque ligne et chaque occurrence de `CHARGE` :

- **Convoi d'essieux** (`ABSC_ESSIEU`, `CHARGE_ESSIEU`) : le convoi glisse le
  long de la ligne, dans un sens ou les deux (`SENS`). L'effet est linéaire
  par morceaux en fonction de la position du convoi, avec des ruptures
  lorsqu'un essieu rencontre un sommet de la ligne ou une extrémité du tablier.
  Les extrêmes sont donc atteints sur l'ensemble fini des positions où un
  essieu est sur un sommet : toutes sont examinées, le résultat est exact.
  Les essieux hors tablier ne comptent pas ; le tablier vide (effet nul) est
  un état de trafic admis.
- **Segments de charge uniforme** (`ABSC_SEGMENT`, `LONG_SEGMENT`,
  `INTENSITE_SEGMENT`, en N/m) : charges de longueur finie liées au convoi
  (chenilles, trains). L'effet devient quadratique par morceaux ; ses extrêmes
  sont aux ruptures (un essieu ou une extrémité de segment sur un sommet de la
  ligne) ou au sommet de la parabole d'un morceau, calculée exactement : le
  placement reste exact.
- **Charge répartie** (`REPARTIE`, intensité linéique q) : elle charge
  librement les zones de chaque signe ; max = q · aire positive,
  min = q · aire négative. Les aires sont exactes, les passages par zéro étant
  découpés.
- Le convoi et la charge répartie s'ajoutent (placements indépendants, comme
  le tandem et la charge uniforme du LM1 de l'EN 1991-2) ; la somme est
  multipliée par `COEF` (coefficient transversal, dynamique, d'ajustement…).

## Syntaxe

```python
TAB = CALC_TRAFIC(
    LIGNE_INFL=(_F(FONCTION=MB, NOM="M_B"), _F(FONCTION=RA, NOM="R_A")),
    CHARGE=(
        _F(NOM="TS_UDL_V1",
           ABSC_ESSIEU=(0.0, 1.2), CHARGE_ESSIEU=(300.0e3, 300.0e3),
           REPARTIE=27.0e3, COEF=1.0, SENS="LES_DEUX"),
        _F(NOM="UDL", REPARTIE=1.0),
    ),
)
```

## Modèles de l'EN 1991-2

`MODELE` remplace la description manuelle des essieux et de la charge répartie
(valeurs caractéristiques du tableau 4.2 et du §4.3.3, en N et N/m²) :

| `MODELE` | Mots-clés | Charge générée |
|---|---|---|
| `LM1` | `RANG_VOIE` (1), `LARGEUR_VOIE` (3,0 m), `CLASSE_TRAFIC` ou `ALPHA_TS` et `ALPHA_UDL` (1,0) | voies 1 à 3 : tandem de deux essieux α_Q·Q_ik à 1,2 m (Q_1k = 300 kN, Q_2k = 200 kN, Q_3k = 100 kN) ; toutes voies : charge répartie α_q·q_ik·w_l (q_1k = 9 kN/m², q_ik = 2,5 kN/m²) |
| `LM2` | `CLASSE_TRAFIC` ou `BETA_Q` (1,0) | un essieu β_Q·400 kN |

`CLASSE_TRAFIC` (1 ou 2) prérègle les coefficients d'ajustement de l'annexe
nationale française (NF EN 1991-2/NA, §4.3.2(3) et §4.3.3(2)), repris du guide
Sétra *Eurocodes 0 et 1 – Application aux ponts-routes et passerelles* (2010),
tableau 2-5 et §1.4 :

| Classe | α_Q1 | α_Qi (i ≥ 2) | α_q1 | α_qi (i ≥ 2) et α_qr | β_Q (LM2) |
|---|---|---|---|---|---|
| 1 | 1,0 | 1,0 | 1,0 | 1,2 | 0,8 |
| 2 | 0,9 | 0,8 | 0,7 | 1,0 | 0,8 |

Sans `CLASSE_TRAFIC`, `ALPHA_TS`, `ALPHA_UDL` et `BETA_Q` valent 1,0 (valeurs
recommandées de l'EN 1991-2) ou la valeur donnée ; ils sont exclusifs de
`CLASSE_TRAFIC`. Les deux classes donnent un LM2 de 320 kN. Le LM2 est ponctuel (surface de contact
non représentée). Chaque voie est une occurrence de `CHARGE` ; son coefficient
de répartition transversale passe par `COEF`.

## Charges du Fascicule 61 titre II

Sur une ligne, une occurrence de `CHARGE` représente une file (Bc, Bt, Mc120)
ou une voie (A(l)) ; sur une surface, les files sont placées en travers de la
chaussée (voir plus bas). t = 9 806,65 N. Les valeurs, coefficients et
géométries des véhicules sont ceux de keta.

| `MODELE` | Mots-clés | Charge générée |
|---|---|---|
| `BC` | `CLASSE_PONT` (1 à 3), `NB_FILE` | camion de 30 t : essieux de 6 t, 12 t, 12 t à 2,25, 6,75 et 8,25 m de l'avant, roues à 2,00 m, empreintes 0,20 et 0,25 m ; longueur 10,50 m, largeur de file 2,50 m, deux camions par file ; b_c |
| `BT` | `CLASSE_PONT` (1 ou 2), `NB_FILE` (1 ou 2) | tandem de deux essieux de 16 t à 0,675 et 2,025 m de l'avant, roues à 2,00 m, empreintes 0,25 × 0,60 m ; largeur de file 3,00 m, un tandem par file ; b_t |
| `MC120` | — | 110 t sur deux chenilles de 6,10 × 1,00 m d'entraxe 3,30 m ; largeur 4,30 m ; jusqu'à dix véhicules par file, distants d'au moins 36,60 m de l'avant de l'un à l'avant du suivant |
| `A_L` | `CLASSE_PONT` (1 à 3), `NB_VOIE_CHARGEE` (ligne : 1 par défaut ; surface : tous les nombres essayés par défaut) | densité max(a_1·A(l), 4 − 0,002 l kN/m²)·a_2·v = max(…)·v_0 par voie, A(l) = 0,23 + 36/(l + 12) t/m² |

Coefficients :

| Classe | a_1 (1, 2, 3, 4, ≥ 5 voies) | v_0 | b_c (1, 2, 3, 4, ≥ 5 files) | b_t |
|---|---|---|---|---|
| 1 | 1 ; 1 ; 0,9 ; 0,75 ; 0,7 | 3,50 m | 1,2 ; 1,1 ; 0,95 ; 0,8 ; 0,7 | 1,0 |
| 2 | 1 ; 0,9 | 3,00 m | 1,0 ; 1,0 | 0,9 |
| 3 | 0,9 ; 0,8 | 2,75 m | 1,0 ; 0,8 | — |

### Modèles ferroviaires (EN 1991-2 §6.3)

| `MODELE` | Mots-clés | Charge générée |
|---|---|---|
| `LM71` | `COEF_CLASSIFICATION` α (0,75 à 1,46, défaut 1) | quatre essieux de 250 kN à 1,6 m et 80 kN/m, le tout multiplié par α |
| `SW0` | `COEF_CLASSIFICATION` α | 133 kN/m sur deux longueurs de 15 m séparées de 5,3 m, multiplié par α |
| `SW2` | — | 150 kN/m sur deux longueurs de 25 m séparées de 7 m |

- **LM71** (fig. 6.1 et §6.8.1) : les 80 kN/m chargent toutes les parties
  favorables de la ligne, sauf les 6,4 m occupés par les essieux (0,8 m de part
  et d'autre des essieux extrêmes) ; les essieux qui soulagent sont négligés.
  Sur la partie positive η⁺ de la ligne, l'extrême est
  80·∫η⁺ + max_r [Σ 250·η⁺(r + d_i) − 80·∫_{r−0,8}^{r+5,6} η⁺] : un convoi de
  quatre essieux et d'un segment négatif, dont la recherche exacte est celle
  des segments. Le minimum s'obtient de même sur la partie négative.
  `ABSC_MAX` est la position du premier essieu.
- **SW/0, SW/2** : motifs fixes glissant sur la ligne.
- Le coefficient dynamique Φ passe par `COEF`. Le train à vide (10 kN/m sur
  les zones de signe) s'obtient par `REPARTIE=10.0e3`.
- **Sur une surface d'influence** (ou une ligne avec répartition
  transversale), la voie a une position fixe : `Y_VOIE` (obligatoire) donne
  son axe, `ECARTEMENT_RAIL` r l'écartement des rails (1,435 m par défaut).
  Chaque charge se partage entre les deux rails dans le rapport 1,25
  (§6.3.5, excentricité e = r/18) : 5/9 sur un rail, 4/9 sur l'autre. La
  ligne de la voie η_v(x) = (5 η(x, y₁) + 4 η(x, y₂))/9 reçoit le placement
  sur lignes ci-dessus ; les deux côtés du rail le plus chargé sont essayés
  et chaque extrême garde le plus défavorable. Une voie par occurrence de
  `CHARGE` ; la répartition par les traverses et le ballast (§6.3.6) n'est
  pas faite.

Placement :

- **Véhicules d'une file** (Bc, Bt, Mc120 et `VEHICULE`) : l'écart entre les
  véhicules d'une file est libre, d'au moins `LONGUEUR` de l'avant de l'un à
  l'avant du suivant (Bc : 4,5 m entre essieux voisins). L'effet d'un
  véhicule est linéaire par morceaux (essieux ponctuels) ; celui de
  plusieurs véhicules, sous les contraintes d'écart, est extrémal en un
  sommet où chaque véhicule est sur une rupture ou à l'écart minimal d'un
  voisin. Les ruptures décalées de multiples de `LONGUEUR` sont donc les
  seules positions à examiner ; une programmation dynamique y choisit le
  meilleur ensemble d'au plus `NB_PAR_FILE` véhicules, un véhicule
  favorable n'étant pas chargé. `ABSC_MAX` et `ABSC2_MAX` donnent l'avant
  du premier et du deuxième véhicule.
- **A(l)** : la densité dépend de la longueur chargée, si bien que charger
  toutes les zones d'un signe n'est pas toujours le cas le plus défavorable.
  Toutes les combinaisons de zones de même signe sont énumérées exactement
  (24 zones au plus) ; `LONG_MAX` et `LONG_MIN` donnent la longueur chargée
  retenue.
- La majoration dynamique δ des charges B (art. 5.5) dépend de l'élément et des
  charges permanentes : elle passe par `COEF`, comme le coefficient
  transversal. Les ponts de 2e et 3e classes reçoivent deux files ou voies
  chargées au plus.

## Véhicule généralisé

`VEHICULE` (mot-clé facteur, une occurrence par véhicule) décrit un
véhicule quelconque, appelé par `CHARGE=_F(VEHICULE='nom', ...)` :

| Mot-clé | Contenu |
|---|---|
| `NOM` | nom du véhicule |
| `ABSC_ESSIEU` | abscisses des centres des essieux depuis l'avant du véhicule [m] |
| `CHARGE_ESSIEU` | charge totale de chaque essieu [N] |
| `ECART_ROUE` | écartement transversal des deux roues d'un essieu [m], une valeur ou une par essieu ; 0 (défaut) : une roue dans l'axe |
| `IMPACT_LONG`, `IMPACT_TRANS` | dimensions de l'empreinte d'une roue [m], une valeur ou une par essieu (défaut 0) |
| `LONGUEUR` | distance minimale de l'avant d'un véhicule à l'avant du suivant dans une file (défaut : arrière de la dernière empreinte) |
| `LARGEUR` | largeur d'une file (défaut : écartement plus largeur d'empreinte) |
| `NB_PAR_FILE` | nombre maximal de véhicules par file (1) |
| `COEF_FILE` | coefficient de la charge selon le nombre de files chargées : 1, 2, … files (défaut : une file, coefficient 1) |
| `DE_FRONT` | `'OUI'` : véhicules homologues des files chargées de front, aux mêmes abscisses et dans le même sens, comme les camions Bc et les tandems Bt (surfaces) ; `'NON'` (défaut) : files placées indépendamment en long |

Dans `CHARGE`, `EMPREINTE='OUI'` répartit les roues sur leurs empreintes
(effets locaux sur dalle) ; par défaut (`'NON'`) les roues sont ponctuelles,
les chenilles du Mc120 restant toujours réparties. `NB_FILE` donne sur une
ligne le nombre de files chargées (coefficient `COEF_FILE` correspondant),
sur une surface le nombre maximal de files.

## Surfaces d'influence et répartition transversale

Une surface d'influence η(x, y), x le long du tablier et y en travers (repère
global), est bilinéaire sur une grille. Elle provient :

- de `SURFACE_INFL=_F(FONCTION=..., MAILLAGE=..., GROUP_NO=...)` : la fonction
  du rang du noeud extraite d'un résultat de `CALC_SURF_INFL`, le même groupe
  de noeuds donnant les coordonnées ; les noeuds doivent former une grille
  en plan ;
- d'une ligne d'influence et d'un coefficient de répartition transversale
  K(y), η = IL(x)·K(y) :
  - table : `Y_TRANS`, `COEF_TRANS` (K linéaire entre les points) ;
  - méthode de Courbon (entretoises rigides, poutres sans raideur de
    torsion) : `Y_POUTRE`, `RIGI_POUTRE` (raideurs relatives, 1 par
    défaut), `NUME_POUTRE`, avec
    K_i(y) = w_i [1/W + (y − y_c)(y_i − y_c)/J], W = Σ w_j,
    y_c = Σ w_j y_j / W, J = Σ w_j (y_j − y_c)².

`CHAUSSEE=(y0, y1)` borne les positions des charges en travers (défaut :
l'étendue de la grille ; obligatoire avec Courbon).

Sur une surface :

- **Véhicules** : les files, de largeur `LARGEUR`, sont placées dans la
  chaussée sans se chevaucher. Pour une file centrée en y_c, chaque essieu
  porte ses roues en y_c ∓ écartement/2 ; la recherche longitudinale de la
  file est celle d'une ligne, dans les deux sens. Pour un placement
  longitudinal fixé, l'effet d'une file est linéaire en y_c entre deux
  positions où une roue rencontre une ligne de la grille : ses extrêmes sont
  à ces positions ou aux bords de la chaussée. Ces positions, décalées de
  multiples de la largeur de file, sont les candidates d'une programmation
  dynamique qui choisit, pour k = 1, 2, … files, le meilleur ensemble ; la
  charge retenue est le maximum de `COEF_FILE(k)` × somme. Le résultat est
  exact pour des roues ponctuelles ; avec des empreintes transversales, les
  milieux des intervalles sont ajoutés aux candidates.
- **Charge répartie** `REPARTIE` (en N/m² sur une surface) : intégrale de la
  partie favorable de η sur la chaussée. La partie de chaque maille découpée
  par le rectangle est intégrée exactement quand son signe est constant
  (une fonction bilinéaire atteint ses extrêmes aux coins) ; sinon elle est
  partagée en triangles suivant ses deux diagonales, la ligne de zéro y est
  droite et le découpage exact, et les deux partages sont moyennés.
- **LM1** (EN 1991-2 §4.2.3 et §4.3.2), une seule occurrence de `CHARGE` pour
  toutes les voies (`RANG_VOIE` et `LARGEUR_VOIE` ignorés) : la chaussée est
  divisée en voies conventionnelles (largeur w < 5,4 m : une voie de 3 m ;
  5,4 ≤ w < 6 m : deux voies de w/2 ; sinon ⌊w/3⌋ voies de 3 m). Les voies de
  rang 1 à 3 portent un tandem (deux essieux α_Q·Q_k à 1,2 m, roues à 2 m,
  centré dans la voie, omis s'il est favorable) ; toutes les voies et l'aire
  résiduelle portent α_q·q_k sur leurs parties défavorables. Les voies de
  rang ≥ 2 et l'aire résiduelle ayant la même densité, l'effet vaut
  α_qr·q_rk × intégrale favorable sur la chaussée, plus, pour chaque voie
  classée, son tandem et l'excédent de sa densité sur sa bande. Les
  positions des trois voies classées, sans chevauchement, sont cherchées
  exhaustivement parmi les positions où une roue ou un bord de voie
  rencontre une ligne de la grille, les bords de chaussée et les sommets des
  paraboles de l'intégrale de bande, décalés de multiples de la largeur de
  voie. `CLASSE_TRAFIC` prérègle les α par rang ; sinon `ALPHA_TS` et
  `ALPHA_UDL` s'appliquent à toutes les voies. `EMPREINTE='OUI'` répartit
  les roues du tandem sur 0,40 × 0,40 m. `ORDO_MAX` est le centre de la voie
  1, `NB_FILE_MAX` le nombre de voies.
- **LM2** : un essieu β_Q·400 kN, roues à 2 m, surfaces de contact 0,35 ×
  0,60 m (`EMPREINTE='OUI'`), n'importe où sur la chaussée.
- **A(l)** (`MODELE='A_L'`) : la chaussée est découpée en voies selon
  l'article 2 du Fascicule 61 (une voie sous 5 m, deux de 5 à 6 m, sinon
  partie entière de la largeur sur 3), de largeur v ; a_2 = v_0/v. Chaque
  ensemble de voies chargées est essayé (deux voies au plus en 2e et 3e
  classes, ou exactement `NB_VOIE_CHARGEE` voies si ce mot-clé est donné),
  avec a_1 selon leur nombre. Les voies d'un ensemble sont chargées sur les
  mêmes zones longitudinales : la surface intégrée sur leur largeur est une
  ligne linéaire par morceaux exacte, sur laquelle la sélection des zones
  (avec le plancher) est celle des lignes. `NB_FILE_MAX` donne le nombre de
  voies chargées, `ORDO_MAX` le centre de la première, `LONG_MAX` la longueur
  chargée.
- Les convois d'essieux sans roues ne sont pas disponibles sur une surface.

### Files de front

Le Fascicule 61 dispose de front les camions homologues des files Bc
(art. 5.2 : « les camions homologues des diverses files sont disposés de
front, tous les camions étant orientés dans le même sens ») et les tandems
Bt (art. 5.3). Pour `BC`, `BT` et un `VEHICULE` défini avec `DE_FRONT='OUI'`,
toutes les files chargées portent donc la même chaîne de véhicules (même
nombre, mêmes abscisses, même sens) ; seule la position transversale des
files varie. Le Mc120 circule en un seul convoi transversal (art. 9.4).

L'effet est linéaire par morceaux en chaque abscisse de véhicule et en
chaque centre de file (roues ponctuelles, surface bilinéaire par maille) :
un optimum est atteint quand chaque abscisse est une position où un essieu
rencontre une ligne de la grille, décalée de multiples de la distance entre
véhicules, et chaque centre une candidate transversale. Les chaînes de
véhicules sur ces positions sont énumérées par séparation et évaluation :
pour une chaîne, le choix des files est la programmation dynamique
transversale ; une chaîne est abandonnée quand la borne « meilleur ensemble
de files sur la partie défavorable de l'effet acquis, plus celle des
véhicules restants » ne dépasse pas l'extremum déjà trouvé. Le résultat est
exact pour des roues ponctuelles. Avec des empreintes, l'effet est
quadratique par morceaux : le milieu des morceaux est ajouté aux candidates,
puis la chaîne et les files sont améliorées alternativement (recherche
exacte de la chaîne pour les files retenues, sommets de paraboles compris,
puis choix des files pour cette chaîne) jusqu'à ce que l'effet ne croisse
plus.

Sans cette règle (`DE_FRONT='NON'`), chaque file est placée pour son propre
extremum, ce qui majore l'effet quand les files ne sont pas sollicitées au
même endroit.

## Table produite

| Colonne | Contenu |
|---|---|
| `LIGNE`, `CHARGE` | noms de la ligne et de la charge |
| `MAX`, `MIN` | effets extrêmes, `COEF` inclus |
| `ABSC_MAX`, `ABSC_MIN` | position du point d'abscisse relative 0 du convoi pour l'extrême du convoi (absente si l'extrême est le tablier vide ou s'il n'y a pas d'essieu) |
| `SENS_MAX`, `SENS_MIN` | `DIRECT` (convoi tel que décrit) ou `INVERSE` (convoi retourné) |
| `ABSC2_MAX`, `ABSC2_MIN` | avant du deuxième véhicule de la file (absente avec un seul véhicule) |
| `ORDO_MAX`, `ORDO_MIN` | surface : centre de la première file (y croissant) |
| `NB_FILE_MAX`, `NB_FILE_MIN` | surface : nombre de files (ou de voies pour LM1 et A(l)) chargées |
| `LONG_MAX`, `LONG_MIN` | A(l) : longueur chargée retenue |

### Détail du placement (`DETAIL='OUI'`)

Sur une ligne d'influence, la table reçoit en plus, pour chaque ligne,
charge et extrême, les forces nodales équivalentes au placement retenu
(colonnes `EXTREMUM` = `MAX` ou `MIN`, `RANG`, `ABSC`, `FORCE`, `COEF`
inclus), aux abscisses de la ligne : essieux répartis par la règle du levier
entre les deux abscisses voisines, charges uniformes (segments, charge
répartie sur les zones de signe) intégrées exactement contre les fonctions
chapeau. La ligne étant linéaire entre ses abscisses, Σ FORCE · η redonne
exactement l'extrême. `AFFE_CHAR_TRAFIC` en fait un chargement. Toutes les
charges sur lignes ont leur détail :

- convois d'essieux et de segments, LM1, LM2, charge répartie ;
- véhicules (Bc, Bt, Mc120, véhicule généralisé) : tous les véhicules de la
  file retenus, dans le sens retenu, empreintes et chenilles réparties sur
  leur longueur, coefficient du nombre de files inclus ;
- A(l) : la densité de la longueur chargée retenue sur chacune des zones
  retenues ;
- LM71 : 80 kN/m · α sur les zones du signe, sauf sous les essieux (6,4 m),
  et les essieux situés sur ces zones seulement (EN 1991-2 §6.8.1) ; SW/0 et
  SW/2 : les deux segments.

Sur une ligne donnée par une table de `CALC_LIGNE_INFL` (`EFFET`, lignes
exactes entre les noeuds par Müller-Breslau), les charges sont données à
leurs positions réelles le long du chemin, et non réparties sur les
abscisses de la table :

- une force (essieu, essieu ferroviaire) : `ABSC` et `FORCE` ;
- une charge uniforme (empreinte, chenille, segment, charge répartie, A(l),
  80 kN/m du LM71) : `ABSC` (début), `ABSC_FIN` et `FORCE_REPARTIE`
  (intensité par mètre) ; les morceaux contigus de même intensité sont
  regroupés, et la décharge du LM71 sous les essieux est une charge de
  signe opposé sur sa fenêtre.

Ces lignes n'ont pas de `RANG`. `CALC_CHAR_BARRE` (mot-clé `TRAFIC`, voir
`charges_barres.md`) les applique à l'intérieur des poutres, et
`POST_BARRE` donne l'effet en toute section. L'effet statique de ce
chargement est l'effet exact du placement retenu ; il diffère de l'extrême
de la table, calculé sur la ligne échantillonnée (`NB_POINT`), de l'erreur
d'interpolation linéaire entre les abscisses de la table. Sur une poutre
continue de 10 intervalles par poutre, cet écart va jusqu'à
1 % ; l'extrême de la table est alors inférieur à l'effet réel (corde d'une
ligne courbe). Augmenter `NB_POINT` le réduit.

Sur une surface de `CALC_SURF_INFL` (`SURFACE_INFL`), les forces vont aux
noeuds de la grille par les fonctions de forme bilinéaires : `RANG` est le
rang du noeud dans `GROUP_NO`, `ABSC` et `ORDONNEE` ses coordonnées X et Y.
Roues et empreintes : produits des intégrales 1D des fonctions chapeau ;
charges uniformes sur les zones de signe : intégrales des fonctions de forme
sur la même région que l'intégrale de l'extrême (cellules coupées par la
ligne de zéro découpées en triangles). Σ FORCE · η redonne donc exactement
l'extrême. Toutes les charges des surfaces ont leur détail : véhicules en
files indépendantes ou de front (toutes les files et tous les véhicules
retenus, coefficient du nombre de files inclus), LM1 (charge répartie sur la
chaussée, supplément et tandem de chaque voie classée), LM2, A(l) (densité
sur les zones retenues de chaque voie chargée), modèles ferroviaires (les
deux rails, côté le plus chargé retenu) et `REPARTIE`. Les surfaces formées
d'une ligne et d'une répartition transversale (`Y_TRANS`, `Y_POUTRE`) n'ont
pas de noeuds : pas de détail (alarme `TRAFIC_20`).

## Limites de cette version

- Sur une surface : véhicules, LM1, LM2 et charge répartie ; le détail de
  toutes les positions (files suivantes, véhicules suivants) est imprimé avec
  `INFO=2` pour la première file seulement.
- Modèles ferroviaires sur surfaces : une voie par occurrence de `CHARGE`,
  sans répartition par les traverses et le ballast (EN 1991-2 §6.3.6).
- Détail du placement (`DETAIL='OUI'`) sur les lignes et les surfaces de
  `CALC_SURF_INFL`, pas sur les répartitions transversales d'une ligne.
- Ligne donnée par une table de `CALC_LIGNE_INFL` (`EFFET`) : le placement
  est optimisé sur la ligne échantillonnée ; un essieu exactement sur une
  discontinuité de la ligne (effort tranchant dans la section) appartient au
  côté retenu par l'extrême, alors que `POST_BARRE` donne la limite à gauche
  de la station : lire l'effort juste à côté de la section.
