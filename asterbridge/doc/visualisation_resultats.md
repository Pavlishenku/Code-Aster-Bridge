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
- ou la palette de commandes : `VS Code Aster: Open results viewer`.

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
- **Envelope** : minimum et maximum sur tous les pas, point par point (par
  exemple les lignes d'influence de `CALC_LIGNE_INFL`, rangées par position de
  la charge).
- **Courbe d'évolution** : un clic sur une barre (ou un noeud pour un champ aux
  noeuds) trace la valeur en ce point en fonction de l'instant du pas. Pour un
  résultat de `CALC_LIGNE_INFL`, c'est la ligne d'influence de la section
  choisie ; pour des modes, la valeur en fonction de la fréquence.
- **Info-bulle** : numéro de maille (celui de code_aster) et groupes, abscisse
  le long de la barre, valeur interpolée.
- Vues X, Y, Z et 3D, rotation (glisser), translation (clic droit ou Maj +
  glisser), zoom à la molette, ajustement par double clic ; repères locaux et
  noeuds affichables.

## Conventions vérifiées

- **Repères locaux** : sans `ORIENTATION`, x va du premier au second noeud,
  y = Z ∧ x normé (horizontal), y = Y global pour un élément vertical, z = x ∧ y.
  Quand le fichier contient `RepLocal_Y` (`IMPR_CONCEPT`, `REPERE_LOCAL='ELNO'`),
  ce sont les axes de l'étude qui sont pris, `ANGL_VRIL` compris. Sans ce
  champ, une section tournée est dessinée avec les axes par défaut.
- **`SIEF_ELGA` des poutres** : les éléments `POU_D_E` et `POU_D_T` y rangent
  les efforts aux deux extrémités et au milieu (`te0144`), bien que le fichier
  MED nomme la famille de Gauss de l'élément ; ils sont dessinés à ces places.
- **Numéros de mailles** : ceux que code_aster écrit dans le fichier (`NUM`),
  pas l'ordre de rangement MED.

## Limites

- Pas de rendu des éléments volumiques (la visionneuse de maillage reste
  disponible pour eux) ; faces dessinées par leurs sommets.
- Les champs par sous-point (poutres multifibres, coques multicouches) ne sont
  pas distingués.
- Sans `RepLocal_Y`, une orientation (`ANGL_VRIL`, `VECT_Y`) n'est pas connue :
  écrire les repères par `IMPR_CONCEPT`.
- Dessin 2D par projection orthographique, sans élimination des parties
  cachées autre que l'ordre des faces.
- La fenêtre n'a pas encore été essayée dans VS Code même ; la webview et le
  thread de lecture l'ont été séparément.
