# coding=utf-8
# --------------------------------------------------------------------
# Copyright (C) 1991 - 2026 - EDF - www.code-aster.org
# This file is part of code_aster.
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

from .cata_comportement import LoiComportement

loi = LoiComportement(
    nom="RELAX_EC2",
    lc_type=("MECANIQUE",),
    doc="""Relaxation 1D des aciers de précontrainte de l'EN 1992-1-1 (3.3.2 (7), classes 1 à 3)
   sous déformation variable : méthode du temps équivalent de l'annexe D, pour les éléments de
   barre (câbles adhérents).""",
    num_lc=82,
    nb_vari=2,
    nom_vari=("SIGRELAX", "TEMPSEQ"),
    mc_mater=("ELAS", "RELAX_EC2"),
    modelisation=("1D",),
    deformation=("PETIT", "PETIT_REAC"),
    algo_inte=("ANALYTIQUE",),
    type_matr_tang=None,
    proprietes=None,
    syme_matr_tang=("Yes",),
    exte_vari=None,
    deform_ldc=("OLD",),
    regu_visc=("No",),
    post_incr=None,
)
