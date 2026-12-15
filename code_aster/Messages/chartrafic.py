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


# Messages of AFFE_CHAR_TRAFIC.

from ..Utilities import _

cata_msg = {
    1: _(
        """
La table ne contient pas le détail des placements : appeler CALC_TRAFIC avec
DETAIL='OUI'.
"""
    ),
    2: _(
        """
Aucune force pour la ligne %(k1)s, la charge %(k2)s et l'extrême %(k3)s :
noms erronés, charge sans détail (véhicule, A(l), modèle ferroviaire, surface)
ou extrême atteint sans charge.
"""
    ),
    3: _(
        """
La force de rang %(i1)d, d'abscisse %(r1)g, ne correspond pas à un noeud du
chemin GROUP_NO : la ligne d'influence doit venir de CALC_LIGNE_INFL sur les
mêmes noeuds, dans le même ordre.
"""
    ),
    4: _(
        """
La force de rang %(i1)d, au point (%(r1)g, %(r2)g), ne correspond pas à un noeud du
groupe GROUP_NO : la surface d'influence doit venir de CALC_SURF_INFL sur le même groupe.
"""
    ),
    5: _(
        """
Les charges de la ligne %(k1)s sont données à leurs positions réelles (ligne
d'influence donnée par une table de CALC_LIGNE_INFL, EFFET) : elles ne sont pas
attachées aux noeuds du chemin.

Conseil :
    Utilisez CALC_CHAR_BARRE(TRAFIC=_F(TABLE=..., LIGNE=..., CHARGE=...,
    GROUP_NO=...)) puis AFFE_CHAR_BARRE, qui appliquent ces charges à
    l'intérieur des poutres ; POST_BARRE donne alors les efforts en tout point.
"""
    ),
}
