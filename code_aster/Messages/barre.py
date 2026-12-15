# --------------------------------------------------------------------
# Copyright (C) 2026 - Anas Hafid
# This file is part of a modified version of code_aster.
#
# code_aster is free software: you can redistribute it and/or modify
# it under the terms of the GNU General Public License as published by
# the Free Software Foundation, either version 3 of the License, or
# (at your option) any later version.
#
# code_aster is distributed in the hope that it will be useful,
# but WITHOUT ANY WARRANTY; without even the implied warranty of
# MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
# GNU General Public License for more details.
#
# You should have received a copy of the GNU General Public License
# along with code_aster.  If not, see <http://www.gnu.org/licenses/>.
# --------------------------------------------------------------------

# Messages of CALC_CHAR_BARRE, POST_BARRE and AFFE_CHAR_BARRE.

from ..Utilities import _

cata_msg = {
    1: _(
        """
Le CARA_ELEM %(k1)s ne définit aucune section de poutre.
"""
    ),
    2: _(
        """
La maille %(k1)s n'est pas un élément de poutre droite accepté ici : POU_D_E ou
POU_D_T, et POU_D_TGV pour POST_BARRE et CALC_CHAR_BARRE (type d'élément %(k2)s).
"""
    ),
    3: _(
        """
La section de la maille %(k1)s doit avoir une aire, des inerties IY, IZ et une
constante de torsion JX strictement positives.
"""
    ),
    4: _(
        """
La maille %(k1)s a une section variable : seules les sections constantes sont
traitées.
"""
    ),
    5: _(
        """
La maille %(k1)s a un centre de cisaillement excentré (EY, EZ non nuls) : ce cas
n'est pas traité.
"""
    ),
    6: _(
        """
Aucun matériau n'est affecté à la maille %(k1)s.
"""
    ),
    7: _(
        """
Le groupe de noeuds %(k1)s doit exister et contenir au moins deux noeuds.
"""
    ),
    8: _(
        """
Aucun élément de poutre du modèle ne relie les noeuds consécutifs %(k1)s et %(k2)s
du chemin.
"""
    ),
    9: _(
        """
Une occurrence de charge ne définit aucune composante non nulle.
"""
    ),
    10: _(
        """
L'abscisse de début (%(r1)f) doit être strictement inférieure à l'abscisse de fin
(%(r2)f).
"""
    ),
    11: _(
        """
Le groupe de mailles %(k1)s n'existe pas.
"""
    ),
    12: _(
        """
Les abscisses relatives doivent être comprises entre 0 et 1, et le début inférieur
à la fin (%(r1)f, %(r2)f).
"""
    ),
    13: _(
        """
L'abscisse %(r1)f est en dehors du chemin, de longueur %(r2)f.
"""
    ),
    14: _(
        """
Les noeuds consécutifs %(k1)s et %(k2)s du chemin sont confondus.
"""
    ),
    15: _(
        """
La matrice de souplesse de la maille %(k1)s est singulière.
"""
    ),
    16: _(
        """
Le champ %(k2)s du résultat %(k1)s n'existe pas au numéro d'ordre %(i1)d.
"""
    ),
    17: _(
        """
Le champ SIEF_ELGA ne contient pas les efforts de la maille %(k1)s au numéro
d'ordre %(i1)d.
"""
    ),
    18: _(
        """
La table %(k1)s contient une composante inconnue : %(k2)s.
"""
    ),
    19: _(
        """
Maille %(k1)s, numéro d'ordre %(i1)d : le déplacement intégré jusqu'au noeud 2
diffère du déplacement calculé (écart relatif %(r1)g).

Conseil :
    Vérifiez que CARA_ELEM et CHAM_MATER sont ceux du calcul.
"""
    ),
    20: _(
        """
La table ne contient pas le paramètre %(k1)s : elle doit être produite par
CALC_CHAR_BARRE.
"""
    ),
    21: _(
        """
La table ne contient aucune force nodale équivalente (lignes TYPE='NODALE').
"""
    ),
    22: _(
        """
Le groupe de noeuds %(k1)s n'existe pas.
"""
    ),
    23: _(
        """
La maille %(k1)s n'est pas un segment à deux noeuds.
"""
    ),
    24: _(
        """
L'extrémité de la maille %(k1)s sur le noeud %(k2)s est détachée deux fois.
"""
    ),
    25: _(
        """
Toutes les mailles attachées au noeud %(k1)s en seraient détachées : ses degrés de
liberté seraient libres.

Conseil :
    Laissez au moins une maille attachée au noeud, ou bloquez-le.
"""
    ),
    26: _(
        """
L'extrémité de la maille %(k1)s est encore le noeud %(k2)s du groupe : elle n'a
pas été détachée.

Conseil :
    Détachez-la d'abord par CREA_MAILLAGE / EXTR_BARRE, avec les mêmes groupes et
    le même excentrement.
"""
    ),
    27: _(
        """
Plusieurs noeuds du groupe correspondent à l'extrémité %(k2)s de la maille %(k1)s.
"""
    ),
    28: _(
        """
Aucune extrémité détachée n'a été trouvée.

Conseil :
    Vérifiez que le maillage du modèle est celui produit par CREA_MAILLAGE /
    EXTR_BARRE et que l'excentrement est le même.
"""
    ),
    29: _(
        """
La table %(k1)s n'a pas de colonne TYPE de type K8 et de colonne réelle %(k3)s
renseignées sur toutes ses lignes de type %(k2)s.
"""
    ),
    30: _(
        """
Aucune charge de la ligne %(k1)s, charge %(k2)s, extremum %(k3)s dans la table
de CALC_TRAFIC donnée sous TRAFIC.

Conseil :
    La table doit être produite par CALC_TRAFIC avec DETAIL='OUI' sur une ligne
    d'influence (les lignes d'une surface, qui portent ORDONNEE, ne sont pas des
    charges le long d'un chemin).
"""
    ),
    31: _(
        """
La table %(k1)s n'est pas une table de détail de CALC_TRAFIC : il lui faut les
colonnes LIGNE, CHARGE, EXTREMUM et ABSC, et FORCE ou FORCE_REPARTIE.
"""
    ),
    32: _(
        """
La charge %(k1)s du calcul agit à l'intérieur des éléments de poutre par %(k2)s :
POST_BARRE ne la prend pas en compte entre les noeuds.

Conseil :
    Les efforts aux noeuds restent justes ; entre les noeuds, décrivez cette
    charge par CALC_CHAR_BARRE (CHARGE_BARRE) si elle produit des efforts en
    travée.
"""
    ),
    33: _(
        """
La maille %(k1)s a une section variable : les forces réparties et la pesanteur du
calcul y sont appliquées par un vecteur de charges approché de l'élément.
POST_BARRE ne les prend pas en compte entre les noeuds.

Conseil :
    Décrivez ces charges par CALC_CHAR_BARRE (CHARGE_BARRE) : leurs forces
    nodales équivalentes et les valeurs en travée sont alors exactes.
"""
    ),
    34: _(
        """
La maille %(k1)s est un élément POU_D_TGV à section variable : la torsion non
uniforme en travée n'est traitée que pour une section constante.
"""
    ),
    35: _(
        """
Maille %(k1)s (POU_D_TGV), numéro d'ordre %(i1)d : les efforts généralisés aux
points de Gauss (SIEF_ELGA) diffèrent de ceux de la solution exacte reconstruite à
partir des déplacements nodaux (écart relatif %(r1)g).

Conseil :
    Vérifiez que CARA_ELEM et CHAM_MATER sont ceux du calcul.
"""
    ),
}
