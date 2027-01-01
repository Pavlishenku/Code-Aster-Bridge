# Visualisation des résultats dans VS Code

La commande **Open results viewer** de l'extension (`editeurs/vs-code-aster/`)
affiche les champs de résultats d'un fichier MED écrit par `IMPR_RESU`, sans
ParaVis ni ParaView. Elle vise les structures à barres et à plaques des
ouvrages d'art ; l'affichage reprend les usages de VS ST1 (diagrammes le long
des barres, étiquettes de valeurs, courbe d'un point au fil des pas).

## Ouverture

- Clic droit sur un fichier `.rmed`, `.med` ou `.mmed` dans l'explorateur,
  puis **Open results viewer** ;
- ou, depuis la visionneuse de maillage d'un fichier MED ouvert, le bouton de
  la barre de titre ;
- ou la palette de commandes : `Code Aster Bridge: Open results viewer`.

Le fichier est lu par h5wasm dans un thread de l'extension : rien à installer,
même comportement sous Windows et Linux.

## Écriture du fichier par code_aster

```python
IMPR_RESU(FORMAT="MED", UNITE=80, RESU=(
    _F(RESULTAT=RESU, NOM_CHAM=("DEPL", "EFGE_ELNO", "REAC_NODA")),
    _F(RESULTAT=MODES, NOM_CHAM="DEPL"),
))
# repères locaux des poutres (facultatif, voir plus bas)
IMPR_CONCEPT(FORMAT="MED", UNITE=80,
             CONCEPT=_F(CARA_ELEM=CARA, MODELE=MODELE, REPERE_LOCAL="ELNO"))
# contraintes par fibre ou par couche : CARA_ELEM est obligatoire
IMPR_RESU(FORMAT="MED", UNITE=80,
          RESU=_F(RESULTAT=RESU, NOM_CHAM="SIEF_ELGA", CARA_ELEM=CARA))
```

## Représentations

Le choix se fait par **Result**, **Field**, **Component** et **Step**. La
représentation dépend du champ :

| Champ | Barres | Plaques |
|---|---|---|
| `DEPL`, `VITE`, `ACCE` (aux noeuds) | déformée, colorée par la composante | déformée, isovaleurs |
| `REAC_NODA`, `FORC_NODA` (aux noeuds) | flèches des forces, valeur de la composante | idem |
| autre champ aux noeuds | couleurs | isovaleurs |
| `EFGE_ELNO`, `SIEF_ELGA`, ... (par élément) | diagramme le long de la barre | isovaleurs |

- **Déformée** : interpolation d'Hermite cubique à partir des translations et
  des rotations des noeuds, forme exacte d'une poutre chargée à ses extrémités ;
  linéaire pour les barres et câbles (sans rotation). L'amplification
  proposée amène le plus grand déplacement de tous les pas au dixième de la
  structure ; **Animate** fait osciller la déformée (modes propres). Pour un
  champ d'efforts, **Deformed** superpose la déformée du `DEPL` du même
  résultat au même numéro d'ordre.
- **Diagrammes** : moments tracés du côté de la fibre tendue, `MFY` selon +z
  local, `MFZ` selon −y local (σ = N/A + MFY·z/Iy − MFZ·y/Iz) ; `VY` selon y,
  `VZ` selon z ; `N`, `MT` et toute autre composante selon l'axe local le plus
  visible dans la vue. Remplissage bleu pour les valeurs positives, rouge pour
  les négatives. L'échelle est la même à tous les pas (plus grande valeur
  absolue sur l'ensemble des pas, réglable par **Size**) ; une valeur inférieure
  à 1e-9 fois cette référence est tenue pour du bruit numérique et n'est pas
  étiquetée.
- **Étiquettes** : extrêmes seulement, toutes (sans chevauchement, les plus
  grandes d'abord) ou aucune.
- **Envelope** : minimum et maximum, point par point, sur tous les pas (par
  exemple les lignes d'influence de `CALC_LIGNE_INFL`, rangées par position de
  la charge) ou sur les combinaisons ; l'info-bulle nomme le cas déterminant.
- **Units** : le fichier MED ne donne pas d'unités ; l'utilisateur déclare celles
  de l'étude, et peut lire en kN, mm et MPa une étude en N et m.
- **Courbe d'évolution** : un clic sur une barre (ou un noeud pour un champ aux
  noeuds) trace la valeur en ce point en fonction de l'instant du pas. Pour un
  résultat de `CALC_LIGNE_INFL`, c'est la ligne d'influence de la section
  choisie ; pour des modes, la valeur en fonction de la fréquence.
- **Info-bulle** : numéro de maille (celui de code_aster) et groupes, abscisse
  le long de la barre, valeur interpolée.
- Vues X, Y, Z et 3D, rotation (glisser), translation (clic droit ou Maj +
  glisser), zoom à la molette, ajustement par double clic ; repères locaux et
  noeuds affichables.

## Diagramme déplié (**Profile**)

Trace une composante le long d'une file de barres, en fonction de la longueur
cumulée. La file se choisit par un groupe de mailles, par des noeuds cliqués dans
la vue (plus court chemin de l'un au suivant) ou par des barres cliquées ; elle
doit former une ligne, sinon la fenêtre dit où elle bifurque.

- Les valeurs des deux côtés de chaque noeud sont gardées : les sauts restent
  visibles, et l'info-bulle donne les deux valeurs.
- Une barre maillée à contresens est relue comme si elle était maillée dans le
  sens de la file : `VZ` et `MFZ` changent de signe, ou `VY` et `MFY` pour une barre
  verticale. Le diagramme de la vue 3D garde, lui, les signes du fichier.
  L'enveloppe est prise après ce changement de signe.
- `MFY` est tracé vers le haut et `MFZ` vers le bas (côté tendu), comme en 3D.
- **Copy** et **CSV** donnent la table (virgule décimale au choix), **SVG** et
  **PNG** le dessin.

## Sous-points (fibres, couches)

Pour un champ `..._ELGA` de poutres multifibres, de coques multicouches ou de
tuyaux, **Sub-point** choisit une fibre (avec ses coordonnées), un point d'une
couche (bas, milieu, haut), ou le maximum, le minimum ou la plus grande valeur
absolue sur tous. Le choix est toujours rappelé dans la ligne d'état. Un
sous-point n'est affiché que sur les mailles de sa section.

## Combinaisons (**Combinations**)

Somme de coefficients par des pas des résultats du fichier, par exemple
1,35 × G + 1,5 × Q, puis enveloppe de plusieurs combinaisons nommées. Elles sont
conservées pour chaque fichier dans l'espace de travail.

**C'est une superposition linéaire** : elle n'a pas de sens pour des résultats non
linéaires (`STAT_NON_LINE`, contact, câbles, plasticité). La fenêtre refuse les
grandeurs qui ne sont pas linéaires (`SIEQ`, `VARI`, ...) et les cas définis sur
des mailles différentes, mais ne peut pas savoir si le calcul était linéaire. Le
maximum sur les sous-points est pris après la combinaison.

## Export (**Export**)

Image PNG à l'échelle choisie, sur fond blanc ou au thème de l'éditeur ; rapport
HTML en français d'un seul fichier : données, vue, diagramme déplié s'il est
ouvert, extrêmes de chaque composante avec leur lieu et leur cas, définition des
combinaisons.

## Conventions vérifiées

- **Repères locaux** : sans `ORIENTATION`, x va du premier au second noeud,
  y = Z ∧ x normé (horizontal), y = Y global pour un élément vertical, z = x ∧ y.
  Quand le fichier contient `RepLocal_Y` (`IMPR_CONCEPT`, `REPERE_LOCAL='ELNO'`),
  ce sont les axes de l'étude qui sont pris, `ANGL_VRIL` compris. Sans ce
  champ, une section tournée est dessinée avec les axes par défaut.
- **`SIEF_ELGA` des poutres** : les éléments `POU_D_E` et `POU_D_T` y rangent
  les efforts aux deux extrémités et au milieu (`te0144`), bien que le fichier
  MED nomme la famille de Gauss de l'élément ; ils sont dessinés à ces places.
- **Contraintes par sous-point** : `IMPR_RESU` les écrit sur des éléments de
  structure MED (`SP_BEAM`, `SP_SHELL`, `SP_PIPE`), le sous-point variant le plus vite,
  puis le point de Gauss, puis la maille ; elles sont dessinées aux points de Gauss.
- **Plaques, champ `..._ELGA`** : la couleur est la moyenne des points de Gauss ; les
  extrêmes du rapport sont pris sur les points de Gauss eux-mêmes.
- **Numéros de mailles** : ceux que code_aster écrit dans le fichier (`NUM`),
  pas l'ordre de rangement MED.

## Limites

- Pas de rendu des éléments volumiques (la visionneuse de maillage reste
  disponible pour eux) ; faces dessinées par leurs sommets.
- **`SIEF_ELNO` et autres champs `..._ELNO` à sous-points** : `IMPR_RESU` les écrit mal
  au format MED (18.2.1) : les sous-points du premier noeud prennent la place des
  noeuds suivants, le reste est perdu, sans alarme. La fenêtre les refuse quand un
  champ `..._ELGA` du même résultat révèle les sous-points ; sinon rien ne permet de
  le voir. Utiliser `SIEF_ELGA`.
- `STRX_ELGA` contient les forces nodales des éléments (signe opposé au premier
  noeud), pas les efforts : prendre `EFGE_ELNO`.
- Diagramme déplié d'une barre à contresens : la règle de signe est celle des axes par
  défaut (z local gardé, y retourné) ; elle n'a pas été vérifiée pour une section
  tournée (`ANGL_VRIL`). Le choix du sous-point d'un tuyau n'a pas été essayé.
- Sans `RepLocal_Y`, une orientation (`ANGL_VRIL`, `VECT_Y`) n'est pas connue :
  écrire les repères par `IMPR_CONCEPT`.
- Dessin 2D par projection orthographique, sans élimination des parties
  cachées autre que l'ordre des faces.
- La fenêtre n'a pas été exercée sous Windows.
