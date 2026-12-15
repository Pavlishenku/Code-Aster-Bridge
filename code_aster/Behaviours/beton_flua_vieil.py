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

from .cata_comportement import LoiComportement

loi = LoiComportement(
    nom="BETON_FLUA_VIEIL",
    lc_type=("MECANIQUE",),
    doc="""Fluage linéaire vieillissant du béton en 1D pour les poutres multifibres : principe de
   superposition avec une fonction de fluage 1/E(t0) + somme J_i(t0) (1 - exp(-(t - t0)/tau_i)),
   module et souplesses vieillissants fonctions de l'âge INST - INST_ORIG, retrait imposé. Intégration exacte
   de chaque chaînon de Kelvin sur un pas (méthode exponentielle), sans itération locale.""",
    num_lc=81,
    nb_vari=19,
    nom_vari=(
        "UKEL1",
        "UKEL2",
        "UKEL3",
        "UKEL4",
        "UKEL5",
        "UKEL6",
        "UKEL7",
        "UKEL8",
        "UKEL9",
        "UKEL10",
        "UKEL11",
        "UKEL12",
        "UKEL13",
        "UKEL14",
        "UKEL15",
        "UKEL16",
        "EPSFLU",
        "EPSRET",
        "INST_ORIG",
    ),
    mc_mater=("ELAS", "BETON_FLUA_VIEIL"),
    modelisation=("1D",),
    deformation=("PETIT",),
    algo_inte=("ANALYTIQUE",),
    type_matr_tang=None,
    proprietes=None,
    syme_matr_tang=("Yes",),
    exte_vari=None,
    deform_ldc=("OLD",),
    regu_visc=("No",),
    post_incr=None,
)
