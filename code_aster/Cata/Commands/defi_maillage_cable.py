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

DEFI_MAILLAGE_CABLE = OPER(
    nom="DEFI_MAILLAGE_CABLE",
    op=85,
    sd_prod=maillage_sdaster,
    fr=tr(
        "Maillage d'un câble de précontrainte le long d'un chemin d'éléments de poutre, "
        "à partir de son tracé, pour DEFI_CABLE_BP"
    ),
    reentrant="n",
    MODELE=SIMP(statut="o", typ=modele_sdaster),
    CARA_ELEM=SIMP(statut="o", typ=cara_elem),
    # ordered nodes of the path, from anchor 1 to anchor 2
    GROUP_NO=SIMP(statut="o", typ=grno),
    TRACE=FACT(
        statut="o",
        min=2,
        max="**",
        ABSC=SIMP(statut="o", typ="R"),
        EY=SIMP(statut="f", typ="R", defaut=0.0),
        EZ=SIMP(statut="f", typ="R", defaut=0.0),
        PENTE_Y=SIMP(statut="f", typ="R"),
        PENTE_Z=SIMP(statut="f", typ="R"),
    ),
    NB_SUBD=SIMP(statut="f", typ="I", defaut=1, val_min=1),
    GROUP_MA_CABLE=SIMP(statut="o", typ=grma),
    GROUP_NO_ANCRAGE=SIMP(statut="o", typ=grno, min=2, max=2),
    INFO=SIMP(statut="f", typ="I", defaut=1, into=(1, 2)),
)
