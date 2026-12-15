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


def _cmp_keywords(nmax):
    return {
        cmp: SIMP(statut="f", typ="R", min=1, max=nmax)
        for cmp in ("FX", "FY", "FZ", "MX", "MY", "MZ")
    }


CALC_CHAR_BARRE = OPER(
    nom="CALC_CHAR_BARRE",
    op=5,
    sd_prod=table_sdaster,
    fr=tr(
        "Charges en travée des éléments de poutre (ponctuelles, réparties "
        "uniformes, linéaires ou paraboliques) : découpage par élément et "
        "forces nodales équivalentes exactes"
    ),
    reentrant="n",
    regles=(AU_MOINS_UN("FORCE_PONCT", "FORCE_REPARTIE", "TRAFIC"),),
    MODELE=SIMP(statut="o", typ=modele_sdaster),
    CARA_ELEM=SIMP(statut="o", typ=cara_elem),
    CHAM_MATER=SIMP(statut="o", typ=cham_mater),
    FORCE_PONCT=FACT(
        statut="f",
        max="**",
        regles=(UN_PARMI("GROUP_NO", "GROUP_MA"), AU_MOINS_UN("FX", "FY", "FZ", "MX", "MY", "MZ")),
        # ordered nodes of a path of beam elements, curvilinear abscissa
        GROUP_NO=SIMP(statut="f", typ=grno),
        b_chemin=BLOC(condition="""exists("GROUP_NO")""", ABSC=SIMP(statut="o", typ="R")),
        # every cell of the group, relative abscissa in the cell
        GROUP_MA=SIMP(statut="f", typ=grma),
        b_mailles=BLOC(
            condition="""exists("GROUP_MA")""",
            ABSC_REL=SIMP(statut="o", typ="R", val_min=0.0, val_max=1.0),
        ),
        REPERE=SIMP(statut="f", typ="TXM", defaut="GLOBAL", into=("GLOBAL", "LOCAL")),
        **_cmp_keywords(1),
    ),
    FORCE_REPARTIE=FACT(
        statut="f",
        max="**",
        regles=(UN_PARMI("GROUP_NO", "GROUP_MA"), AU_MOINS_UN("FX", "FY", "FZ", "MX", "MY", "MZ")),
        GROUP_NO=SIMP(statut="f", typ=grno),
        b_chemin=BLOC(
            condition="""exists("GROUP_NO")""",
            ABSC_DEBUT=SIMP(statut="f", typ="R"),
            ABSC_FIN=SIMP(statut="f", typ="R"),
        ),
        GROUP_MA=SIMP(statut="f", typ=grma),
        b_mailles=BLOC(
            condition="""exists("GROUP_MA")""",
            ABSC_REL_DEBUT=SIMP(statut="f", typ="R", defaut=0.0, val_min=0.0, val_max=1.0),
            ABSC_REL_FIN=SIMP(statut="f", typ="R", defaut=1.0, val_min=0.0, val_max=1.0),
        ),
        # PROJETE: intensities per unit length projected on the plane
        # normal to each global axis
        REPERE=SIMP(statut="f", typ="TXM", defaut="GLOBAL", into=("GLOBAL", "LOCAL", "PROJETE")),
        # 1 value: uniform; 2: linear (start, end); 3: parabolic (start, middle, end)
        **_cmp_keywords(3),
    ),
    # governing traffic arrangement of CALC_TRAFIC (DETAIL='OUI') on an
    # influence line: forces and uniform loads at their positions on the path
    TRAFIC=FACT(
        statut="f",
        max="**",
        TABLE=SIMP(statut="o", typ=table_sdaster),
        LIGNE=SIMP(statut="o", typ="TXM"),
        CHARGE=SIMP(statut="o", typ="TXM"),
        EXTREMUM=SIMP(statut="f", typ="TXM", defaut="MAX", into=("MAX", "MIN")),
        # nodes of the running path, in the order of CALC_LIGNE_INFL
        GROUP_NO=SIMP(statut="o", typ=grno),
        DIRECTION=SIMP(statut="f", typ="R", min=3, max=3, defaut=(0.0, 0.0, -1.0)),
        COEF=SIMP(statut="f", typ="R", defaut=1.0),
    ),
    TITRE=SIMP(statut="f", typ="TXM"),
    INFO=SIMP(statut="f", typ="I", defaut=1, into=(1, 2)),
)
