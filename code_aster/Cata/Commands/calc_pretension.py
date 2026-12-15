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

CALC_PRETENSION = OPER(
    nom="CALC_PRETENSION",
    op=87,
    sd_prod=table_sdaster,
    fr=tr(
        "Tension d'un toron de précontrainte par prétension au relâchement : transmission "
        "par adhérence (EN 1992-1-1 8.10.2.2) et longueurs gainées, pour DEFI_CABLE_BP"
    ),
    reentrant="n",
    regles=(UN_PARMI("LONG_TRANSMISSION", "EC2"),),
    MAILLAGE=SIMP(statut="o", typ=maillage_sdaster),
    GROUP_MA=SIMP(statut="o", typ=grma),
    GROUP_NO_ANCRAGE=SIMP(statut="o", typ=grno, min=2, max=2),
    TENSION=SIMP(statut="o", typ="R", val_min=0.0),
    LONG_GAINE=SIMP(statut="f", typ="R", min=2, max=2, val_min=0.0, defaut=(0.0, 0.0)),
    LONG_TRANSMISSION=SIMP(statut="f", typ="R", val_min=0.0),
    EC2=FACT(
        statut="f",
        DIAMETRE=SIMP(statut="o", typ="R", val_min=0.0),
        SECTION=SIMP(statut="o", typ="R", val_min=0.0),
        FCTD=SIMP(statut="o", typ="R", val_min=0.0),
        TYPE_ARMATURE=SIMP(statut="f", typ="TXM", defaut="TORON", into=("TORON", "FIL_CRANTE")),
        RELACHEMENT=SIMP(
            statut="f", typ="TXM", defaut="PROGRESSIF", into=("PROGRESSIF", "BRUSQUE")
        ),
        ADHERENCE=SIMP(statut="f", typ="TXM", defaut="BONNE", into=("BONNE", "MEDIOCRE")),
    ),
    VALEUR=SIMP(
        statut="f", typ="TXM", defaut="MOYENNE", into=("MOYENNE", "INFERIEURE", "SUPERIEURE")
    ),
    LOI=SIMP(statut="f", typ="TXM", defaut="LINEAIRE", into=("LINEAIRE", "PARABOLIQUE")),
    INFO=SIMP(statut="f", typ="I", defaut=1, into=(1, 2)),
)
