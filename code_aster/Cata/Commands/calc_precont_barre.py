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

CALC_PRECONT_BARRE = OPER(
    nom="CALC_PRECONT_BARRE",
    op=83,
    sd_prod=table_sdaster,
    fr=tr(
        "Câble de précontrainte le long d'un chemin d'éléments de poutre : tracé, "
        "tension après frottement et recul d'ancrage, charges équivalentes exactes"
    ),
    reentrant="n",
    regles=(UN_PARMI("TENSION_INIT", "TABLE_TENSION"),),
    MODELE=SIMP(statut="o", typ=modele_sdaster),
    CARA_ELEM=SIMP(statut="o", typ=cara_elem),
    CHAM_MATER=SIMP(statut="o", typ=cham_mater),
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
    # tension from the jacking force, friction and draw-in
    TENSION_INIT=SIMP(statut="f", typ="R", val_min=0.0),
    b_tension=BLOC(
        condition="""exists("TENSION_INIT")""",
        regles=(PRESENT_PRESENT("RECUL_ANCRAGE", "MODULE_CABLE", "AIRE_CABLE"),),
        TYPE_ANCRAGE=SIMP(statut="o", typ="TXM", min=2, max=2, into=("ACTIF", "PASSIF")),
        FROT_COURB=SIMP(statut="f", typ="R", defaut=0.0, val_min=0.0),
        FROT_LINE=SIMP(statut="f", typ="R", defaut=0.0, val_min=0.0),
        RECUL_ANCRAGE=SIMP(statut="f", typ="R", val_min=0.0),
        MODULE_CABLE=SIMP(statut="f", typ="R", val_min=0.0),
        AIRE_CABLE=SIMP(statut="f", typ="R", val_min=0.0),
    ),
    # tension given by the rows CABLE of a table (CALC_PERTES_PRECONT)
    TABLE_TENSION=SIMP(statut="f", typ=table_sdaster),
    NB_SUBD=SIMP(statut="f", typ="I", defaut=8, val_min=1),
    INFO=SIMP(statut="f", typ="I", defaut=1, into=(1, 2)),
)
