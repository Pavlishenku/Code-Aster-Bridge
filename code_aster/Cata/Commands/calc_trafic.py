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


def C_VEHICULE_TRAFIC():
    """Generalised vehicles, also used by CALC_TRAFIC_NL."""
    return FACT(
        statut="f",
        max="**",
        NOM=SIMP(statut="o", typ="TXM", validators=LongStr(1, 16)),
        # axle centres from the front of the vehicle, total axle loads
        ABSC_ESSIEU=SIMP(statut="o", typ="R", max="**"),
        CHARGE_ESSIEU=SIMP(statut="o", typ="R", max="**", val_min=0.0),
        # wheel gauge, footprint length and width: one value or one per axle
        ECART_ROUE=SIMP(statut="f", typ="R", max="**", val_min=0.0),
        IMPACT_LONG=SIMP(statut="f", typ="R", max="**", val_min=0.0),
        IMPACT_TRANS=SIMP(statut="f", typ="R", max="**", val_min=0.0),
        # length (least distance between vehicles of a file), width of a file
        LONGUEUR=SIMP(statut="f", typ="R", val_min=0.0),
        LARGEUR=SIMP(statut="f", typ="R", val_min=0.0),
        NB_PAR_FILE=SIMP(statut="f", typ="I", defaut=1, val_min=1),
        # vehicles of the loaded files abreast (same abscissae, same direction),
        # as the Bc trucks and Bt tandems of the Fascicule 61 (influence surfaces)
        DE_FRONT=SIMP(statut="f", typ="TXM", defaut="NON", into=("OUI", "NON")),
        # coefficient by number of loaded files (1, 2, ...)
        COEF_FILE=SIMP(statut="f", typ="R", max="**", val_min=0.0),
    )


def C_CHARGE_TRAFIC():
    """Traffic loads, also used by CALC_TRAFIC_NL."""
    return FACT(
        statut="o",
        max="**",
        regles=(
            AU_MOINS_UN("MODELE", "VEHICULE", "ABSC_ESSIEU", "ABSC_SEGMENT", "REPARTIE"),
            EXCLUS("VEHICULE", "MODELE"),
            EXCLUS("VEHICULE", "ABSC_ESSIEU"),
            EXCLUS("VEHICULE", "ABSC_SEGMENT"),
            EXCLUS("MODELE", "ABSC_ESSIEU"),
            EXCLUS("MODELE", "ABSC_SEGMENT"),
            ENSEMBLE("ABSC_SEGMENT", "LONG_SEGMENT", "INTENSITE_SEGMENT"),
            EXCLUS("MODELE", "REPARTIE"),
            ENSEMBLE("ABSC_ESSIEU", "CHARGE_ESSIEU"),
        ),
        NOM=SIMP(statut="o", typ="TXM", validators=LongStr(1, 24)),
        # EN 1991-2 load models (characteristic values of table 4.2, in N and N/m2)
        # and Fascicule 61 titre II loads (one file or lane)
        MODELE=SIMP(
            statut="f",
            typ="TXM",
            into=("LM1", "LM2", "BC", "BT", "MC120", "A_L", "LM71", "SW0", "SW2"),
        ),
        b_rail=BLOC(
            condition="""is_in("MODELE", ('LM71', 'SW0'))""",
            # load classification factor alpha (EN 1991-2 6.3.2(3)P)
            COEF_CLASSIFICATION=SIMP(
                statut="f", typ="R", defaut=1.0, into=(0.75, 0.83, 0.91, 1.0, 1.1, 1.21, 1.33, 1.46)
            ),
        ),
        # track on an influence surface (EN 1991-2 6.3.5): axis Y_VOIE, rails
        # ECARTEMENT_RAIL apart, wheel loads in the ratio 1.25 (e = r / 18)
        b_voie=BLOC(
            condition="""is_in("MODELE", ('LM71', 'SW0', 'SW2'))""",
            Y_VOIE=SIMP(statut="f", typ="R"),
            ECARTEMENT_RAIL=SIMP(statut="f", typ="R", defaut=1.435, val_min=0.0),
        ),
        b_lm1=BLOC(
            condition="""equal_to("MODELE", 'LM1')""",
            regles=(EXCLUS("CLASSE_TRAFIC", "ALPHA_TS"), EXCLUS("CLASSE_TRAFIC", "ALPHA_UDL")),
            RANG_VOIE=SIMP(statut="f", typ="I", defaut=1, val_min=1),
            LARGEUR_VOIE=SIMP(statut="f", typ="R", defaut=3.0, val_min=0.0),
            # French national annex (NF EN 1991-2/NA, 4.3.2(3)); default alpha = 1.0
            CLASSE_TRAFIC=SIMP(statut="f", typ="I", into=(1, 2)),
            ALPHA_TS=SIMP(statut="f", typ="R", val_min=0.0),
            ALPHA_UDL=SIMP(statut="f", typ="R", val_min=0.0),
        ),
        b_lm2=BLOC(
            condition="""equal_to("MODELE", 'LM2')""",
            regles=(EXCLUS("CLASSE_TRAFIC", "BETA_Q"),),
            # French national annex: beta_Q = 0.8 (320 kN) whatever the class
            CLASSE_TRAFIC=SIMP(statut="f", typ="I", into=(1, 2)),
            BETA_Q=SIMP(statut="f", typ="R", val_min=0.0),
        ),
        b_bc=BLOC(
            condition="""equal_to("MODELE", 'BC')""",
            CLASSE_PONT=SIMP(statut="o", typ="I", into=(1, 2, 3)),
            # number of loaded Bc files (coefficient bc on a line, maximum on a surface)
            NB_FILE=SIMP(statut="f", typ="I", val_min=1),
        ),
        b_bt=BLOC(
            condition="""equal_to("MODELE", 'BT')""",
            CLASSE_PONT=SIMP(statut="o", typ="I", into=(1, 2)),
            NB_FILE=SIMP(statut="f", typ="I", into=(1, 2)),
        ),
        b_al=BLOC(
            condition="""equal_to("MODELE", 'A_L')""",
            CLASSE_PONT=SIMP(statut="o", typ="I", into=(1, 2, 3)),
            # number of loaded lanes, for the coefficient a1 (line: 1 by default;
            # surface: every number of lanes is tried by default)
            NB_VOIE_CHARGEE=SIMP(statut="f", typ="I", val_min=1),
        ),
        VEHICULE=SIMP(statut="f", typ="TXM", validators=LongStr(1, 16)),
        b_veh=BLOC(
            condition="""exists("VEHICULE")""", NB_FILE=SIMP(statut="f", typ="I", val_min=1)
        ),
        # tyre footprints of the vehicles (tracks are always distributed)
        EMPREINTE=SIMP(statut="f", typ="TXM", defaut="NON", into=("OUI", "NON")),
        ABSC_ESSIEU=SIMP(statut="f", typ="R", max="**"),
        CHARGE_ESSIEU=SIMP(statut="f", typ="R", max="**", val_min=0.0),
        ABSC_SEGMENT=SIMP(statut="f", typ="R", max="**"),
        LONG_SEGMENT=SIMP(statut="f", typ="R", max="**", val_min=0.0),
        INTENSITE_SEGMENT=SIMP(statut="f", typ="R", max="**", val_min=0.0),
        SENS=SIMP(statut="f", typ="TXM", defaut="LES_DEUX", into=("LES_DEUX", "DIRECT", "INVERSE")),
        REPARTIE=SIMP(statut="f", typ="R", val_min=0.0),
        COEF=SIMP(statut="f", typ="R", defaut=1.0),
    )


CALC_TRAFIC = OPER(
    nom="CALC_TRAFIC",
    op=182,
    sd_prod=table_sdaster,
    fr=tr(
        "Effets extrêmes de charges de trafic (convois d'essieux, charge répartie) "
        "placées sur des lignes d'influence"
    ),
    reentrant="n",
    regles=(AU_MOINS_UN("LIGNE_INFL", "SURFACE_INFL"),),
    LIGNE_INFL=FACT(
        statut="f",
        max="**",
        regles=(
            UN_PARMI("FONCTION", "TABLE"),
            EXCLUS("Y_TRANS", "Y_POUTRE"),
            ENSEMBLE("Y_TRANS", "COEF_TRANS"),
            ENSEMBLE("Y_POUTRE", "NUME_POUTRE"),
        ),
        FONCTION=SIMP(statut="f", typ=fonction_sdaster),
        # or a column of a table against ABSC (CALC_LIGNE_INFL with EFFET): a
        # repeated abscissa gives the two limits of a jump of the line
        TABLE=SIMP(statut="f", typ=table_sdaster),
        b_table=BLOC(
            condition="""exists("TABLE")""",
            NOM_PARA=SIMP(statut="o", typ="TXM", validators=LongStr(1, 16)),
        ),
        NOM=SIMP(statut="f", typ="TXM", validators=LongStr(1, 24)),
        # transverse distribution: eta(x, y) = IL(x) K(y)
        Y_TRANS=SIMP(statut="f", typ="R", max="**"),
        COEF_TRANS=SIMP(statut="f", typ="R", max="**"),
        # Courbon (rigid cross-beams): girder positions, relative stiffnesses
        Y_POUTRE=SIMP(statut="f", typ="R", max="**"),
        RIGI_POUTRE=SIMP(statut="f", typ="R", max="**", val_min=0.0),
        NUME_POUTRE=SIMP(statut="f", typ="I", val_min=1),
    ),
    SURFACE_INFL=FACT(
        statut="f",
        max="**",
        FONCTION=SIMP(statut="o", typ=fonction_sdaster),
        MAILLAGE=SIMP(statut="o", typ=maillage_sdaster),
        GROUP_NO=SIMP(statut="o", typ=grno),
        NOM=SIMP(statut="f", typ="TXM", validators=LongStr(1, 24)),
    ),
    # transverse bounds of the carriageway (global Y)
    CHAUSSEE=SIMP(statut="f", typ="R", min=2, max=2),
    VEHICULE=C_VEHICULE_TRAFIC(),
    CHARGE=C_CHARGE_TRAFIC(),
    TITRE=SIMP(statut="f", typ="TXM"),
    # governing arrangements on lines as equivalent nodal forces (rows
    # EXTREMUM, RANG, ABSC, FORCE), for AFFE_CHAR_TRAFIC
    DETAIL=SIMP(statut="f", typ="TXM", defaut="NON", into=("OUI", "NON")),
    INFO=SIMP(statut="f", typ="I", defaut=1, into=(1, 2)),
)
