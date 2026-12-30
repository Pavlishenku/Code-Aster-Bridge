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

from ..Language.DataStructure import *
from ..Language.Syntax import *


def C_EFFET_COQUE(NOM_CHAM):
    """Keywords of an effect computed from the generalized forces EFGE_ELNO of
    the cells (CALC_SURF_INFL, POST_POINT_CHAUD)."""
    condition = """equal_to("NOM_CHAM", '%s')""" % NOM_CHAM
    face = SIMP(statut="f", typ="TXM", defaut="SUP", into=("SUP", "MOY", "INF"))
    if NOM_CHAM == "EFGE":
        # mean over the cells of GROUP_MA that hold the node
        return BLOC(
            condition=condition,
            GROUP_MA=SIMP(statut="o", typ=grma),
            GROUP_NO=SIMP(statut="o", typ=grno),
            NOM_CMP=SIMP(
                statut="o",
                typ="TXM",
                into=("NXX", "NYY", "NXY", "MXX", "MYY", "MXY", "QX", "QY")
                + ("N", "VY", "VZ", "MT", "MFY", "MFZ"),
            ),
        )
    if NOM_CHAM == "SIGM":
        return BLOC(
            condition=condition,
            GROUP_MA=SIMP(statut="o", typ=grma),
            GROUP_NO=SIMP(statut="o", typ=grno),
            NIVE_COUCHE=face,
            NOM_CMP=SIMP(statut="o", typ="TXM", into=("SIXX", "SIYY", "SIXY")),
        )
    # stress along DIRECTION, extrapolated to the weld toe ORIGINE
    return BLOC(
        condition=condition,
        regles=(EXCLUS("EXTRAPOLATION", "DISTANCE"),),
        GROUP_MA=SIMP(statut="o", typ=grma),
        ORIGINE=SIMP(statut="o", typ="R", min=3, max=3),
        DIRECTION=SIMP(statut="o", typ="R", min=3, max=3),
        NIVE_COUCHE=face,
        # FIN: 0.4 t, 1.0 t; QUADRATIQUE: 0.4 t, 0.9 t, 1.4 t; GROSSIER: 0.5 t, 1.5 t
        EXTRAPOLATION=SIMP(statut="f", typ="TXM", into=("FIN", "QUADRATIQUE", "GROSSIER")),
        DISTANCE=SIMP(statut="f", typ="R", min=2, max=3, val_min=0.0),
    )
