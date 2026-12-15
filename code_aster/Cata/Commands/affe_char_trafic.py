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


from ..Commons import *
from ..Language.DataStructure import *
from ..Language.Syntax import *

AFFE_CHAR_TRAFIC = MACRO(
    nom="AFFE_CHAR_TRAFIC",
    op=OPS("code_aster.MacroCommands.affe_char_trafic_ops.affe_char_trafic_ops"),
    sd_prod=char_meca,
    fr=tr(
        "Chargement du placement de trafic le plus défavorable trouvé par "
        "CALC_TRAFIC (DETAIL='OUI') sur une ligne ou une surface d'influence"
    ),
    reentrant="n",
    MODELE=SIMP(statut="o", typ=modele_sdaster),
    TABLE=SIMP(statut="o", typ=table_sdaster),
    LIGNE=SIMP(statut="o", typ="TXM"),
    CHARGE=SIMP(statut="o", typ="TXM"),
    EXTREMUM=SIMP(statut="f", typ="TXM", defaut="MAX", into=("MAX", "MIN")),
    # nodes of the running path, in the order of CALC_LIGNE_INFL, or the
    # nodes of the influence surface (CALC_SURF_INFL)
    GROUP_NO=SIMP(statut="o", typ=grno),
    DIRECTION=SIMP(statut="f", typ="R", min=3, max=3, defaut=(0.0, 0.0, -1.0)),
    # tolerance on the abscissae of the table against the path
    PRECISION=SIMP(statut="f", typ="R", defaut=1.0e-6, val_min=0.0),
    INFO=SIMP(statut="f", typ="I", defaut=1, into=(1, 2)),
)
