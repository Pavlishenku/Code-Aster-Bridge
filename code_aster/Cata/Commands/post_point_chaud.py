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

POST_POINT_CHAUD = OPER(
    nom="POST_POINT_CHAUD",
    op=102,
    sd_prod=table_sdaster,
    fr=tr(
        "Contraintes en face supérieure ou inférieure des coques et contraintes structurales "
        "au point chaud d'un pied de cordon de soudure"
    ),
    reentrant="n",
    # result with the field EFGE_ELNO
    RESULTAT=SIMP(statut="o", typ=(evol_elas, evol_noli)),
    CARA_ELEM=SIMP(statut="f", typ=cara_elem),
    EFFET=FACT(
        statut="o",
        max="**",
        NOM=SIMP(statut="o", typ="TXM", validators=LongStr(1, 16)),
        NOM_CHAM=SIMP(statut="o", typ="TXM", into=("EFGE", "SIGM", "POINT_CHAUD")),
        b_efge=C_EFFET_COQUE("EFGE"),
        b_sigm=C_EFFET_COQUE("SIGM"),
        b_point=C_EFFET_COQUE("POINT_CHAUD"),
    ),
    TITRE=SIMP(statut="f", typ="TXM"),
    INFO=SIMP(statut="f", typ="I", defaut=1, into=(1, 2)),
)
