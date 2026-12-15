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

CALC_LOI_DIFFEREE = OPER(
    nom="CALC_LOI_DIFFEREE",
    op=67,
    sd_prod=table_sdaster,
    fr=tr(
        "Propriétés différées d'un béton selon un règlement (EC2 annexe B, fib Model Code 2010, "
        "CEB-FIP MC90-99, BPEL 91) : résistance et module en fonction de l'âge, coefficient de "
        "fluage, fonction de fluage, retraits endogène et de dessiccation, relaxation des "
        "armatures de précontrainte"
    ),
    reentrant="n",
    regles=(UN_PARMI("AGE", "DUREE"),),
    REGLEMENT=SIMP(statut="o", typ="TXM", into=("EC2", "FIB_2010", "CEB_MC90_99", "BPEL")),
    F_CK=SIMP(
        statut="o",
        typ="R",
        val_min=0.0,
        fr=tr("Résistance caractéristique à 28 jours (fc28 pour le BPEL), en Pa"),
    ),
    HUMIDITE=SIMP(statut="o", typ="R", val_min=0.0, val_max=100.0, fr=tr("Humidité relative (%)")),
    AIRE=SIMP(statut="o", typ="R", val_min=0.0, fr=tr("Aire de la section, en m²")),
    PERIMETRE=SIMP(
        statut="o", typ="R", val_min=0.0, fr=tr("Périmètre de la section exposé au séchage, en m")
    ),
    CIMENT=SIMP(
        statut="f",
        typ="TXM",
        defaut="N",
        into=("S", "N", "R"),
        fr=tr("Classe de ciment : lent (S), normal (N) ou rapide (R)"),
    ),
    b_eurocode=BLOC(
        condition="""not equal_to("REGLEMENT", "BPEL")""",
        GRANULAT=SIMP(
            statut="f",
            typ="TXM",
            into=("QUARTZITE", "BASALTE", "CALCAIRE", "GRES"),
            fr=tr("Nature des granulats (module d'élasticité)"),
        ),
        AGE_SECHAGE=SIMP(
            statut="o", typ="R", val_min=0.0, fr=tr("Âge du béton au début du séchage, en jours")
        ),
        ACIER=FACT(
            statut="f",
            max=1,
            fr=tr("Relaxation d'une armature de précontrainte tendue à l'âge de chargement"),
            SIGMA_INIT=SIMP(statut="o", typ="R", val_min=0.0, fr=tr("Contrainte initiale, en Pa")),
            F_PK=SIMP(statut="o", typ="R", val_min=0.0, fr=tr("Résistance caractéristique, en Pa")),
            RHO_1000=SIMP(
                statut="o", typ="R", val_min=0.0, fr=tr("Relaxation à 1000 heures, en pour cent")
            ),
            CLASSE_RELAX=SIMP(
                statut="f",
                typ="I",
                defaut=2,
                into=(1, 2, 3),
                fr=tr("Classe de relaxation de l'EN 1992-1-1, 3.3.2"),
            ),
        ),
    ),
    b_bpel=BLOC(
        condition="""equal_to("REGLEMENT", "BPEL")""",
        POURC_ARMATURE=SIMP(
            statut="f",
            typ="R",
            defaut=0.0,
            val_min=0.0,
            fr=tr("Rapport de la section des armatures adhérentes à celle du béton (rho_s)"),
        ),
        ACIER=FACT(
            statut="f",
            max=1,
            fr=tr("Relaxation d'une armature de précontrainte tendue à l'âge de chargement"),
            SIGMA_INIT=SIMP(statut="o", typ="R", val_min=0.0, fr=tr("Contrainte initiale, en Pa")),
            F_PK=SIMP(statut="o", typ="R", val_min=0.0, fr=tr("Résistance caractéristique, en Pa")),
            RHO_1000=SIMP(
                statut="o", typ="R", val_min=0.0, fr=tr("Relaxation à 1000 heures, en pour cent")
            ),
            TYPE_RELAX=SIMP(
                statut="f",
                typ="TXM",
                defaut="TBR",
                into=("TBR", "RN", "AUTRE"),
                fr=tr("Armature à très basse relaxation (TBR), relaxation normale (RN) ou autre"),
            ),
        ),
    ),
    AGE_CHARGEMENT=SIMP(
        statut="o", typ="R", max="**", fr=tr("Âges de chargement t0 du béton, en jours")
    ),
    AGE=SIMP(statut="f", typ="R", max="**", fr=tr("Âges t du béton, en jours")),
    DUREE=SIMP(
        statut="f",
        typ="R",
        max="**",
        val_min=0.0,
        fr=tr("Durées t - t0 depuis chaque âge de chargement, en jours"),
    ),
    TITRE=SIMP(statut="f", typ="TXM"),
    INFO=SIMP(statut="f", typ="I", defaut=1, into=(1, 2)),
)
