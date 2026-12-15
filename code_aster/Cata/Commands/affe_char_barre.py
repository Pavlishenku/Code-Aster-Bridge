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

AFFE_CHAR_BARRE = MACRO(
    nom="AFFE_CHAR_BARRE",
    op=OPS("code_aster.MacroCommands.affe_char_barre_ops.affe_char_barre_ops"),
    sd_prod=char_meca,
    fr=tr(
        "Chargement des forces nodales équivalentes aux charges en travée "
        "calculées par CALC_CHAR_BARRE"
    ),
    reentrant="n",
    MODELE=SIMP(statut="o", typ=modele_sdaster),
    TABLE=SIMP(statut="o", typ=table_sdaster),
    INFO=SIMP(statut="f", typ="I", defaut=1, into=(1, 2)),
)
