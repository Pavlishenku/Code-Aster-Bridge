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

# Messages of CALC_TRAFIC.

from ..Utilities import _

cata_msg = {
    1: _(
        """
Charge %(k1)s : ABSC_ESSIEU et CHARGE_ESSIEU doivent avoir le même nombre de valeurs.
"""
    ),
    2: _(
        """
La ligne d'influence %(k1)s doit être une fonction réelle à interpolation linéaire
(INTERPOL=('LIN', 'LIN')), comme celles que produit RECU_FONCTION.
"""
    ),
    3: _(
        """
La ligne d'influence %(k1)s doit comporter au moins deux points.
"""
    ),
    4: _(
        """
Charge %(k1)s : ABSC_SEGMENT, LONG_SEGMENT et INTENSITE_SEGMENT doivent avoir le même
nombre de valeurs.
"""
    ),
    5: _(
        """
La charge A(l) ne traite pas plus de %(i1)d zones de même signe sur une ligne
d'influence (énumération exacte des combinaisons de zones).
"""
    ),
    6: _(
        """
Charge %(k1)s : les ponts de 2e et de 3e classe du Fascicule 61 ne reçoivent
pas plus de deux files ou voies chargées.
"""
    ),
    7: _(
        """
Les noeuds du groupe %(k1)s ne forment pas une grille rectangulaire en plan
(abscisses X et ordonnées Y du repère global, chaque point de la grille une seule fois),
ou le groupe n'existe pas dans le maillage.
"""
    ),
    8: _(
        """
La surface d'influence %(k1)s compte %(i1)d valeurs alors que le groupe de noeuds en
compte %(i2)d, ou ses abscisses ne sont pas les rangs des noeuds (fonction produite
par RECU_FONCTION sur un résultat de CALC_SURF_INFL avec le même groupe).
"""
    ),
    9: _(
        """
Répartition transversale de la ligne %(k1)s : Y_TRANS (strictement croissant) et
COEF_TRANS doivent avoir le même nombre de valeurs, au moins deux ; RIGI_POUTRE
autant de valeurs que Y_POUTRE ; NUME_POUTRE au plus le nombre de poutres.
"""
    ),
    11: _(
        """
La méthode de Courbon (ligne %(k1)s) demande les bords de la chaussée (CHAUSSEE).
"""
    ),
    12: _(
        """
Charge %(k1)s : sur une surface d'influence (ou une ligne avec répartition transversale),
seuls les véhicules (VEHICULE, MODELE='BC', 'BT', 'MC120'), les modèles LM1, LM2, A_L,
LM71, SW0 et SW2 et la charge répartie REPARTIE (en N/m²) sont disponibles dans cette version.
"""
    ),
    13: _(
        """
Charge %(k1)s : NB_FILE dépasse le nombre de coefficients de files du véhicule (%(i1)d).
"""
    ),
    14: _(
        """
Charge %(k1)s : la largeur d'une file du véhicule (LARGEUR) doit être positive et
ne pas dépasser la largeur de la chaussée.
"""
    ),
    15: _(
        """
Le véhicule %(k1)s n'est défini par aucune occurrence de VEHICULE.
"""
    ),
    16: _(
        """
Véhicule %(k1)s : CHARGE_ESSIEU doit avoir autant de valeurs que ABSC_ESSIEU ;
ECART_ROUE, IMPACT_LONG et IMPACT_TRANS une seule valeur ou une par essieu.
"""
    ),
    17: _(
        """
Charge %(k1)s : NB_VOIE_CHARGEE (%(i1)d) dépasse le nombre de voies de la chaussée (%(i2)d).
"""
    ),
    18: _(
        """
Charge %(k1)s : un modèle ferroviaire sur une surface d'influence (ou une ligne avec
répartition transversale) demande l'ordonnée Y_VOIE de l'axe de la voie.
"""
    ),
    19: _(
        """
Table %(k1)s : la colonne %(k2)s et la colonne ABSC doivent être réelles, de même
longueur, les abscisses croissantes (une abscisse répétée porte les deux limites d'un saut).
"""
    ),
    20: _(
        """
Charge %(k1)s : le détail du placement (DETAIL='OUI') sur une surface n'est produit que pour
les surfaces de CALC_SURF_INFL (SURFACE_INFL), dont les points sont les noeuds d'un groupe.
"""
    ),
}
