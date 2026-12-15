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


"""CALC_REGLAGE_CABLE: tuning of cables, hangers or stays by imposed shortenings.

Each unknown is a uniform shortening strain x of a group of elements, imposed
as a temperature change dT = -x / ALPHA (code_aster subtracts the thermal
strain from the element forces, whereas a PRE_EPSI load is not) or, with
VARIABLE="LONGUEUR_VIDE" in nonlinear analysis, exactly on the unstressed
length of CABLE elements: l0* = (1 - x) l0 through the command variable EPSA
(EPSAXX = -x). The tuning itself is CALC_REGLAGE (Fortran), the bounds of the
shortenings being passed as bounds of the increments:

- LINEAIRE: one static analysis per unknown (unit shortening), the column
  being the difference with the base state; one solve.
- NON_LINEAIRE: Newton on the shortenings. At the iterate x_k, the columns
  are finite differences (R(x_k + PAS e_i) - R(x_k)) / PAS of STAT_NON_LINE
  analyses; x_{k+1} = x_k + dx until |dx| <= RESI_RELA |x_{k+1}|. The
  temperature rises linearly from instant 0 to instant 1 (constant after).
"""

from ..Cata.Syntax import _F
from ..CodeCommands import (
    AFFE_MATERIAU,
    CALC_CHAMP,
    CALC_REGLAGE,
    CREA_CHAMP,
    CREA_RESU,
    CREA_TABLE,
    MECA_STATIQUE,
    STAT_NON_LINE,
)
from ..Messages import UTMESS
from ..Objects import EntityType
from ..Utilities import force_list

_FORCES = ("REAC_NODA", "FORC_NODA")
_STRESSES = ("SIEF_ELNO", "EFGE_ELNO")


def _alpha_of_groups(chmat, groups):
    """Return the thermal expansion coefficient of the material on 'groups'."""
    mesh = chmat.getMesh()
    default = None
    bycell = {}
    for lmat, entity in chmat.getMaterialsOnMeshEntities():
        if entity.getType() == EntityType.AllMeshEntitiesType:
            default = lmat
            bycell = {}
        else:
            for cell in mesh.getCells(entity.getNames()):
                bycell[cell] = lmat
    alphas = set()
    for cell in mesh.getCells(groups):
        alpha = None
        for mat in bycell.get(cell, default) or []:
            try:
                alpha = mat.getValueReal("ELAS", "ALPHA")
            except Exception:
                continue
        if not alpha:
            UTMESS("F", "REGLAGECABLE_1", valk=" ".join(groups))
        alphas.add(alpha)
    if len(alphas) != 1:
        UTMESS("F", "REGLAGECABLE_2", valk=" ".join(groups))
    return alphas.pop()


class _Tuning:
    """Analyses of the structure under a set of shortenings."""

    def __init__(self, args):
        self.args = args
        self.chmat = args["CHAM_MATER"]
        self.mesh = self.chmat.getMesh()
        self.nonlin = args["TYPE_CALCUL"] == "NON_LINEAIRE"
        self.length = self.nonlin and args.get("VARIABLE") == "LONGUEUR_VIDE"
        self.groups = [force_list(occ["GROUP_MA"]) for occ in args["INCONNUE"]]
        if self.length:
            self.alphas = None
        else:
            self.alphas = [_alpha_of_groups(self.chmat, grp) for grp in self.groups]
        fields = [occ["NOM_CHAM"] for occ in args["CIBLE"]]
        self.force = [name for name in _FORCES if name in fields]
        self.stress = [name for name in _STRESSES if name in fields]

    def _temperature(self, value):
        return CREA_CHAMP(
            TYPE_CHAM="NOEU_TEMP_R",
            OPERATION="AFFE",
            MAILLAGE=self.mesh,
            AFFE=_F(TOUT="OUI", NOM_CMP="TEMP", VALE=value),
        )

    def _unstressed(self, x):
        """Material field of the unstressed lengths (1 - x) l0 (EPSA, CABLE)."""
        cmp = ("EPXX", "EPYY", "EPZZ", "EPXY", "EPXZ", "EPYZ")
        fields = []
        for scale in (0.0, 1.0):
            fields.append(
                CREA_CHAMP(
                    TYPE_CHAM="ELNO_EPSI_R",
                    OPERATION="AFFE",
                    MODELE=self.args["MODELE"],
                    AFFE=[
                        _F(GROUP_MA=grp, NOM_CMP=cmp, VALE=(-scale * xi, 0.0, 0.0, 0.0, 0.0, 0.0))
                        for grp, xi in zip(self.groups, x)
                    ],
                )
            )
        evol = CREA_RESU(
            OPERATION="AFFE",
            TYPE_RESU="EVOL_VARC",
            AFFE=(
                _F(NOM_CHAM="EPSA_ELNO", CHAM_GD=fields[0], INST=0.0),
                _F(NOM_CHAM="EPSA_ELNO", CHAM_GD=fields[1], INST=1.0),
            ),
        )
        groups = sorted({name for grp in self.groups for name in grp})
        varc = _F(
            GROUP_MA=groups,
            NOM_VARC="EPSA",
            EVOL=evol,
            NOM_CHAM="EPSA_ELNO",
            PROL_GAUCHE="CONSTANT",
            PROL_DROITE="CONSTANT",
        )
        return AFFE_MATERIAU(MAILLAGE=self.mesh, CHAM_MATER=self.chmat, AFFE_VARC=varc)

    def material(self, x):
        """Material field imposing the shortenings x (one per unknown)."""
        if self.length:
            return self._unstressed(x)
        varc = []
        for grp, alpha, xi in zip(self.groups, self.alphas, x):
            if xi == 0.0:
                continue
            field = self._temperature(-xi / alpha)
            if self.nonlin:
                evol = CREA_RESU(
                    OPERATION="AFFE",
                    TYPE_RESU="EVOL_THER",
                    AFFE=(
                        _F(NOM_CHAM="TEMP", CHAM_GD=self._temperature(0.0), INST=0.0),
                        _F(NOM_CHAM="TEMP", CHAM_GD=field, INST=1.0),
                    ),
                )
                varc.append(
                    _F(
                        GROUP_MA=grp,
                        NOM_VARC="TEMP",
                        EVOL=evol,
                        PROL_GAUCHE="CONSTANT",
                        PROL_DROITE="CONSTANT",
                        VALE_REF=0.0,
                    )
                )
            else:
                varc.append(_F(GROUP_MA=grp, NOM_VARC="TEMP", CHAM_GD=field, VALE_REF=0.0))
        if not varc:
            return self.chmat
        return AFFE_MATERIAU(MAILLAGE=self.mesh, CHAM_MATER=self.chmat, AFFE_VARC=varc)

    def analysis(self, x):
        """State of the structure under the shortenings x."""
        args = self.args
        common = dict(
            MODELE=args["MODELE"],
            CHAM_MATER=self.material(x),
            EXCIT=[_F(**occ) for occ in args["EXCIT"]],
        )
        if args.get("CARA_ELEM") is not None:
            common["CARA_ELEM"] = args["CARA_ELEM"]
        if self.nonlin:
            for key in ("COMPORTEMENT", "INCREMENT", "NEWTON", "CONVERGENCE"):
                if args.get(key) is not None:
                    common[key] = [_F(**occ) for occ in force_list(args[key])]
            res = STAT_NON_LINE(**common)
        else:
            res = MECA_STATIQUE(**common)
        if self.force or self.stress:
            calc = dict(reuse=res, RESULTAT=res)
            if self.force:
                calc["FORCE"] = self.force
            if self.stress:
                calc["CONTRAINTE"] = self.stress
            res = CALC_CHAMP(**calc)
        return res

    def solve(self, base, columns, step, x):
        """One tuning by CALC_REGLAGE around 'base' (shortenings x): increments
        and targets."""
        args = self.args
        ibase = base.getLastIndex()
        unknowns = []
        for occ, res, xi in zip(args["INCONNUE"], columns, x):
            unknown = dict(
                RESULTAT=res,
                NUME_ORDRE=res.getLastIndex(),
                RESU_REFE=base,
                NUME_ORDRE_REFE=ibase,
                PAS=step,
                NOM=occ["NOM"],
                COUT=occ["COUT"],
            )
            for key in ("VALE_MIN", "VALE_MAX"):
                if occ.get(key) is not None:
                    unknown[key] = occ[key] - xi
            unknowns.append(_F(**unknown))
        targets = [_F(**{k: v for k, v in occ.items() if v is not None}) for occ in args["CIBLE"]]
        table = CALC_REGLAGE(
            BASE=_F(RESULTAT=base, NUME_ORDRE=ibase),
            INCONNUE=unknowns,
            CIBLE=targets,
            INFO=args["INFO"],
        )
        values = table.EXTR_TABLE().values()
        dx = [f for e, f in zip(values["ENTITE"], values["FACTEUR"]) if e.strip() == "INCONNUE"]
        rows = [
            (n, vb, vc, va)
            for e, n, vb, vc, va in zip(
                values["ENTITE"],
                values["NOM"],
                values["VALE_BASE"],
                values["VALE_CIBLE"],
                values["VALE_ATTEINTE"],
            )
            if e.strip() == "CIBLE"
        ]
        return dx, rows


def _unit(n, i, value):
    vect = [0.0] * n
    vect[i] = value
    return vect


def calc_reglage_cable_ops(self, **args):
    """Execute the command."""
    if args["CHAM_MATER"].hasExternalStateVariable():
        UTMESS("F", "REGLAGECABLE_3")
    for i, occ in enumerate(args["INCONNUE"]):
        if occ.get("NOM") is None:
            occ["NOM"] = "INCONNUE_%d" % (i + 1)
    tuning = _Tuning(args)
    nunk = len(tuning.groups)
    x = [0.0] * nunk

    if tuning.nonlin:
        step = args["PAS"]
        for iteration in range(1, args["ITER_MAXI"] + 1):
            base = tuning.analysis(x)
            columns = [
                tuning.analysis([xi + d for xi, d in zip(x, _unit(nunk, i, step))])
                for i in range(nunk)
            ]
            dx, rows = tuning.solve(base, columns, step, x)
            x = [xi + d for xi, d in zip(x, dx)]
            norm = max(abs(xi) for xi in x)
            incr = max(abs(d) for d in dx)
            UTMESS("I", "REGLAGECABLE_4", vali=iteration, valr=(incr, norm))
            if incr <= args["RESI_RELA"] * norm:
                break
        else:
            UTMESS("F", "REGLAGECABLE_5", vali=args["ITER_MAXI"])
    else:
        iteration = 1
        base = tuning.analysis(x)
        columns = [tuning.analysis(_unit(nunk, i, 1.0)) for i in range(nunk)]
        dx, rows = tuning.solve(base, columns, 1.0, x)
        x = dx

    result = args.get("RESULTAT")
    if result is not None:
        self.register_result(tuning.analysis(x), result)

    alphas = tuning.alphas or [1.0] * nunk
    names = [occ["NOM"] for occ in args["INCONNUE"]] + [r[0] for r in rows]
    nrow = len(names)
    table = CREA_TABLE(
        LISTE=(
            _F(PARA="ENTITE", LISTE_K=["INCONNUE"] * nunk + ["CIBLE"] * len(rows)),
            _F(PARA="NOM", LISTE_K=names),
            _F(PARA="RACCOURCISSEMENT", LISTE_R=x, NUME_LIGN=list(range(1, nunk + 1))),
            _F(
                PARA="EPSAXX" if tuning.length else "DELTA_TEMP",
                LISTE_R=[-xi if tuning.length else -xi / a for xi, a in zip(x, alphas)],
                NUME_LIGN=list(range(1, nunk + 1)),
            ),
            _F(
                PARA="VALE_CIBLE",
                LISTE_R=[r[2] for r in rows],
                NUME_LIGN=list(range(nunk + 1, nrow + 1)),
            ),
            _F(
                PARA="VALE_ATTEINTE",
                LISTE_R=[r[3] for r in rows],
                NUME_LIGN=list(range(nunk + 1, nrow + 1)),
            ),
            _F(PARA="NB_ITER", LISTE_I=[iteration] * nrow),
        )
    )
    return table
