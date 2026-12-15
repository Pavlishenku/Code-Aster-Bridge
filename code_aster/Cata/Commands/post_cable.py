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
from ..Commons import *
from ..Language.DataStructure import *
from ..Language.Syntax import *

POST_CABLE = OPER(
    nom="POST_CABLE",
    op=97,
    sd_prod=table_sdaster,
    fr=tr(
        "Tension et forme exactes le long des éléments CABLE_CATENAIRE d'un "
        "résultat non linéaire, charges réparties FORCE_POUTRE comprises"
    ),
    reentrant="n",
    RESULTAT=SIMP(statut="o", typ=evol_noli),
    GROUP_MA=SIMP(statut="o", typ=grma),
    NUME_ORDRE=SIMP(statut="f", typ="I", max="**"),
    # points per element, evenly spaced along the unstrained length
    NB_POINT=SIMP(statut="f", typ="I", defaut=11, val_min=2),
    TITRE=SIMP(statut="f", typ="TXM"),
    INFO=SIMP(statut="f", typ="I", defaut=1, into=(1, 2)),
)
