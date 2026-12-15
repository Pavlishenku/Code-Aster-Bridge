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

CALC_FORME_CABLE = OPER(
    nom="CALC_FORME_CABLE",
    op=8,
    sd_prod=table_sdaster,
    fr=tr(
        "Recherche de forme d'un câble porteur (méthode des longueurs à vide, "
        "chaînette élastique, câble plan ou spatial, suspentes verticales ou inclinées)"
    ),
    reentrant="n",
    regles=(UN_PARMI("FLECHE", "TENSION_H"), ENSEMBLE("FLECHE", "ABSC_FLECHE")),
    # anchorages (x, z) for a plane cable, (x, y, z) for a spatial one;
    # x along the bridge (increasing from left to right), z up
    POINT_GAUCHE=SIMP(statut="o", typ="R", min=2, max=3),
    POINT_DROIT=SIMP(statut="o", typ="R", min=2, max=3),
    RIGI_AXIALE=SIMP(statut="o", typ="R", val_min=0.0),
    # weight per unit unstrained length
    POIDS_LINEIQUE=SIMP(statut="f", typ="R", defaut=0.0, val_min=0.0),
    SUSPENTE=FACT(
        statut="f",
        max=1,
        regles=(EXCLUS("COTE_PIED", "POINT_PIED"),),
        ABSC=SIMP(statut="o", typ="R", max="**"),
        # downward (vertical) load carried by each hanger
        CHARGE=SIMP(statut="o", typ="R", max="**"),
        # vertical hangers: elevation of each foot
        COTE_PIED=SIMP(statut="f", typ="R", max="**"),
        # inclined hangers: foot of each hanger, (x, z) or (x, y, z) in sequence
        POINT_PIED=SIMP(statut="f", typ="R", max="**"),
        RIGI_AXIALE=SIMP(statut="f", typ="R", val_min=0.0),
        # hanger weight per unit unstrained length (with COTE_PIED or POINT_PIED)
        POIDS_LINEIQUE=SIMP(statut="f", typ="R", val_min=0.0),
    ),
    # back stays over frictionless saddles at POINT_GAUCHE / POINT_DROIT
    RETENUE=FACT(
        statut="f",
        max=2,
        regles=(
            PRESENT_PRESENT("ABSC", "CHARGE"),
            PRESENT_PRESENT("COTE_PIED", "ABSC"),
            PRESENT_PRESENT("FLECHE", "ABSC_FLECHE"),
            EXCLUS("FLECHE", "TENSION_H"),
        ),
        COTE=SIMP(statut="o", typ="TXM", into=("GAUCHE", "DROIT")),
        POINT_ANCRAGE=SIMP(statut="o", typ="R", min=2, max=3),
        RIGI_AXIALE=SIMP(statut="f", typ="R", val_min=0.0),
        POIDS_LINEIQUE=SIMP(statut="f", typ="R", val_min=0.0),
        # saddle: GLISSANTE (tension of the main cable), FIXE (own sag or H)
        SELLE=SIMP(statut="f", typ="TXM", defaut="GLISSANTE", into=("GLISSANTE", "FIXE")),
        # side-span hangers (vertical), as SUSPENTE: abscissas, loads, feet
        ABSC=SIMP(statut="f", typ="R", max="**"),
        CHARGE=SIMP(statut="f", typ="R", max="**"),
        COTE_PIED=SIMP(statut="f", typ="R", max="**"),
        # fixed saddle: sag below the chord at ABSC_FLECHE, or horizontal tension
        FLECHE=SIMP(statut="f", typ="R"),
        ABSC_FLECHE=SIMP(statut="f", typ="R"),
        TENSION_H=SIMP(statut="f", typ="R"),
        # flexibility of the tower top at the saddle (displacement per unit
        # force), (x, z) or (x, y, z); POINT_GAUCHE / POINT_DROIT are then the
        # saddle positions under no cable force
        SOUPLESSE_PYLONE=SIMP(statut="f", typ="R", min=2, max=3, val_min=0.0),
    ),
    FLECHE=SIMP(statut="f", typ="R"),
    ABSC_FLECHE=SIMP(statut="f", typ="R"),
    TENSION_H=SIMP(statut="f", typ="R"),
    PRECISION=SIMP(statut="f", typ="R", defaut=1.0e-10, val_min=0.0),
    ITER_MAXI=SIMP(statut="f", typ="I", defaut=50, val_min=1),
    INFO=SIMP(statut="f", typ="I", defaut=1, into=(1, 2)),
)
