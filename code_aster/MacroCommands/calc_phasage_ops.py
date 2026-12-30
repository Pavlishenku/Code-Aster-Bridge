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

"""CALC_PHASAGE: structure built in phases, in small or large displacements.

Each phase is solved by STAT_NON_LINE on the model of the elements active in
the phase (AFFE_MODELE on their groups), from the state of the previous phase
(ETAT_INIT: stresses SIGM, internal variables VARI and, for the multifibre
beams, generalised strains STRX) and for the displacement increment of the
phase:

- an element activated in the phase starts without stress; its strain is
  that of the displacement increments from its activation (stress-free birth
  where its nodes are, the incremental stress update of the behaviour);
- a support blocks the increments of the components given from its phase
  on (a value given is imposed during its phase); a released support or a
  deactivated element no longer balances the stresses of the previous
  phase, and STAT_NON_LINE carries the released forces into the structure;
- the loads, defined on the complete model, are passed to each phase model
  as their assembled vector (AFFE_CHAR_MECA/VECT_ASSE): a load added in a
  phase is ramped over the phase, a load kept stays at its value, a load
  removed is no longer applied.

- an element activated in the phase starts with zero internal variables
  (the state of the complete model is zero on the groups not active);
  for BETON_FLUA_VIEIL, the origin of ages INST_ORIG is set to the start of
  the phase minus the age given in ACTIVER, so that the functions of the law
  are those of the age of the group (creep, shrinkage and modulus from its
  own casting).

The fields of the state are kept on the complete model, built on templates
(FieldOnCellsReal from the behaviour and CARA_ELEM) which carry the
sub-points of the multifibre beams, and restricted to the active groups of
each phase.

The result is defined on the complete model: cumulated displacement DEPL
(sum of the increments), stresses SIEF_ELGA, internal variables VARI_ELGA,
generalised strains STRX_ELGA (when the elements have them) and reactions
REAC_NODA of the active elements, zero elsewhere, at every instant of the
phases.

In large displacements (DEFORMATION='GROT_GDEP' in COMPORTEMENT), each phase
starts from the cumulated displacement (ETAT_INIT/DEPL), the supports hold the
position their nodes have reached (imposed through a field, AFFE_CHAR_CINE/
EVOL_IMPO, interpolated over the phase for the values given), and the
increment of the phase is the difference with its start. The beams, whose
large-displacement formulation is incremental, are born without stress where
their nodes are, with the orientation of CARA_ELEM in their state STRX; the
cables (CABLE) are born with the unstressed length of CHAM_MATER (command
variable EPSA, or the length of the mesh): the method of the unstressed
state. A tangent pose follows the finite rotation of the attachment node.
"""

import math

from ..Cata.Syntax import _F
from ..CodeCommands import AFFE_CHAR_CINE, AFFE_CHAR_MECA, AFFE_MODELE, ASSE_VECTEUR
from ..CodeCommands import AFFE_MATERIAU, CALC_CHAMP, CALC_VECT_ELEM, CREA_CHAMP, CREA_RESU
from ..CodeCommands import CREA_TABLE
from ..CodeCommands import DEFI_FONCTION, DEFI_LIST_REEL, DEFI_MATERIAU, NUME_DDL, RECU_TABLE
from ..CodeCommands import STAT_NON_LINE
from ..Messages import UTMESS, MasquerAlarme, RetablirAlarme
from ..Objects import FieldOnCellsReal, FieldOnNodesReal, PhysicalProblem
from ..Utilities import force_list

COMPONENTS = ("DX", "DY", "DZ", "DRX", "DRY", "DRZ", "GRX")
TRANSLATIONS = ("DX", "DY", "DZ")
ROTATIONS = ("DRX", "DRY", "DRZ")
# internal variable of BETON_FLUA_VIEIL holding the origin of ages
INST_ORIG = 19
# plates whose large-displacement formulation (moderate rotations about the mesh) cannot
# hold an element born in a rotated position
PLATES = ("DKT", "DST", "Q4G", "DKTG", "Q4GG")
# fields of the state carried from a phase to the next one
STATE = (
    ("SIEF_ELGA", "SIEF_R", "SIGM"),
    ("VARI_ELGA", "VARI_R", "VARI"),
    ("STRX_ELGA", "STRX_R", "STRX"),
)
# components of the state of the beams holding the angles of their orientation
ANGLES = ("ALPHA", "BETA", "GAMMA")


def rotation(vector):
    """Matrix of the finite rotation of a rotation vector (Rodrigues)."""
    angle = math.sqrt(sum(value * value for value in vector))
    skew = [
        [0.0, -vector[2], vector[1]],
        [vector[2], 0.0, -vector[0]],
        [-vector[1], vector[0], 0.0],
    ]
    square = [[sum(skew[i][k] * skew[k][j] for k in range(3)) for j in range(3)] for i in range(3)]
    if angle < 1.0e-8:
        first, second = 1.0, 0.5
    else:
        first, second = math.sin(angle) / angle, (1.0 - math.cos(angle)) / angle**2
    return [
        [float(i == j) + first * skew[i][j] + second * square[i][j] for j in range(3)]
        for i in range(3)
    ]


def _kw(occ):
    return {key: value for key, value in occ.items() if value is not None}


class Phasing:
    """State of the construction between the phases."""

    def __init__(self, args):
        self.model = args["MODELE"]
        self.mesh = self.model.getMesh()
        self.common = dict(CHAM_MATER=args["CHAM_MATER"])
        if args.get("CARA_ELEM") is not None:
            self.common["CARA_ELEM"] = args["CARA_ELEM"]
        self.numbering = NUME_DDL(MODELE=self.model)
        self.solver = {}
        for key in ("NEWTON", "CONVERGENCE", "SOLVEUR"):
            if args.get(key) is not None:
                self.solver[key] = [_F(**_kw(occ)) for occ in force_list(args[key])]
        self.compor = [_F(**_kw(occ)) for occ in force_list(args.get("COMPORTEMENT") or [])]
        if not self.compor:
            self.compor = [_F(RELATION="ELAS", DEFORMATION="PETIT")]
        self.large = any(occ.get("DEFORMATION") == "GROT_GDEP" for occ in self.compor)
        self.orientation = None  # orientation of the beams, CARA_ELEM .CARORIEN
        self.active = {}  # group of cells -> modelisation, in activation order
        self.supports = {}  # group of nodes -> blocked components
        self.loads = []  # loads applied
        self.vectors = {}  # load name -> assembled vector on the complete model
        self.depl = FieldOnNodesReal(self.numbering)
        self.state = {}  # field name -> field of the complete model at the end of the last phase
        self.ages = {}  # group born in the phase -> its age
        self.tendons = {}  # tendon name -> its groups, tension vector, injected or not
        self.zeros = {}  # ungrouted groups -> templates of the complete model
        self.old = []  # groups active before the phase
        self.tangent = []  # groups born tangent in the phase
        self.flagged = []  # COQUE_3D groups born displaced in the phase (ELAS, GROT_GDEP)
        self.posed = {}  # node -> instant of its pose and its displacement then
        self.depls = {}  # instant -> cumulated displacement
        self.dofs = {}  # node -> component -> dof of the complete numbering
        for dof, (node, cmp) in enumerate(self.numbering.getNodeAndComponentFromDOF()):
            self.dofs.setdefault(node, {})[cmp.strip()] = dof
        self.result = None
        self.time = args["INST_INIT"]

    def vector(self, load):
        """Assembled vector of a load on the complete model."""
        name = load.getName()
        if name not in self.vectors:
            vel = CALC_VECT_ELEM(OPTION="CHAR_MECA", CHARGE=load, **self.common)
            self.vectors[name] = ASSE_VECTEUR(VECT_ELEM=vel, NUME_DDL=self.numbering)
        return self.vectors[name]

    def phase_load(self, load, model, numbering, phase):
        """The load passed to the model of the phase; refused if part of it is lost."""
        return self.phase_vector(self.vector(load), load.getName(), model, numbering, phase)

    def phase_vector(self, full, name, model, numbering, phase):
        """A vector of the complete model passed to the model of the phase as a load."""
        part = CREA_CHAMP(
            TYPE_CHAM="NOEU_DEPL_R",
            OPERATION="ASSE",
            MODELE=model,
            NUME_DDL=numbering,
            ASSE=_F(TOUT="OUI", CHAM_GD=full),
        )
        total = full.norm("NORM_2")
        if total > 0.0 and abs(part.norm("NORM_2") - total) > 1.0e-10 * total:
            UTMESS("F", "PHASAGE_6", valk=(name, phase))
        return AFFE_CHAR_MECA(MODELE=model, VECT_ASSE=part)

    def tendon(self, cable, phase):
        """Groups and tension vector of a tendon stressed in a phase.

        The forces of the tension are those of the stresses of DEFI_CABLE_BP on the
        cable alone, its nodes held (internal forces of the cable, as in CALC_PRECONT),
        assembled with the opposite sign on the complete model: the forces the tendon
        applies to the structure through its kinematic relations."""
        table = RECU_TABLE(CO=cable, NOM_TABLE="CABLE_GL").EXTR_TABLE()
        if (
            table.ADHERENT.values()[0].strip() != "OUI"
            or table.TYPE_MAILLE.values()[0].strip() != "SEG2"
        ):
            UTMESS("F", "PHASAGE_12", valk=cable.getName())
        groups = sorted(
            set(RECU_TABLE(CO=cable, NOM_TABLE="CABLE_BP").EXTR_TABLE().NOM_CABLE.values())
        )
        groups = [group.strip() for group in groups]
        model = AFFE_MODELE(
            MAILLAGE=self.mesh,
            AFFE=_F(GROUP_MA=groups, PHENOMENE="MECANIQUE", MODELISATION="BARRE"),
        )
        # the nodes being held, the stresses are those of DEFI_CABLE_BP whatever the modulus
        steel = DEFI_MATERIAU(ELAS=_F(E=1.0, NU=0.0))
        MasquerAlarme("MECANONLINE5_74")
        evol = STAT_NON_LINE(
            MODELE=model,
            CHAM_MATER=AFFE_MATERIAU(MAILLAGE=self.mesh, AFFE=_F(GROUP_MA=groups, MATER=steel)),
            CARA_ELEM=self.common["CARA_ELEM"],
            EXCIT=(
                _F(
                    CHARGE=AFFE_CHAR_MECA(
                        MODELE=model, DDL_IMPO=_F(GROUP_MA=groups, DX=0.0, DY=0.0, DZ=0.0)
                    )
                ),
                _F(
                    CHARGE=AFFE_CHAR_MECA(
                        MODELE=model,
                        RELA_CINE_BP=_F(CABLE_BP=cable, SIGM_BPEL="OUI", RELA_CINE="NON"),
                    )
                ),
            ),
            COMPORTEMENT=_F(RELATION="ELAS", GROUP_MA=groups),
            INCREMENT=_F(LIST_INST=DEFI_LIST_REEL(VALE=(0.0, 1.0))),
        )
        RetablirAlarme("MECANONLINE5_74")
        evol = CALC_CHAMP(reuse=evol, RESULTAT=evol, FORCE="FORC_NODA")
        forces = CREA_CHAMP(
            TYPE_CHAM="NOEU_DEPL_R", OPERATION="EXTR", RESULTAT=evol, NOM_CHAM="FORC_NODA", INST=1.0
        )
        vector = CREA_CHAMP(
            TYPE_CHAM="NOEU_DEPL_R",
            OPERATION="ASSE",
            MODELE=self.model,
            NUME_DDL=self.numbering,
            ASSE=(
                _F(TOUT="OUI", CHAM_GD=FieldOnNodesReal(self.numbering)),
                _F(GROUP_MA=groups, CHAM_GD=forces, COEF_R=-1.0),
            ),
        )
        return dict(cable=cable, groups=groups, vector=vector, grouted=False, phase=phase)

    def ungrouted(self):
        """Cell groups of the tendons stressed and not grouted."""
        return sorted(
            group
            for tendon in self.tendons.values()
            if not tendon["grouted"]
            for group in tendon["groups"]
        )

    def phase_compor(self):
        """Behaviour of the phase: the one given, none in the ungrouted tendons."""
        groups = self.ungrouted()
        if not groups:
            return self.compor
        return self.compor + [_F(RELATION="SANS", GROUP_MA=groups)]

    def active_compor(self, compor):
        """Occurrences of a behaviour restricted to the active cells (STAT_NON_LINE refuses
        an occurrence whose cells are not in the model)."""
        cells = set()
        for group in self.active:
            cells.update(self.mesh.getCells(group))
        kept = []
        for occ in compor:
            occ = dict(occ)
            if occ.get("GROUP_MA") is not None:
                groups = [
                    group
                    for group in force_list(occ["GROUP_MA"])
                    if cells.intersection(self.mesh.getCells(group))
                ]
                if not groups:
                    continue
                occ["GROUP_MA"] = groups
            kept.append(_F(**occ))
        return kept

    def zero(self, quantity, final=False):
        """Zero field of a quantity on the complete model, shaped by the behaviour of the
        phase, or by the behaviour given (final) (the templates are built on the complete
        model, the one of CARA_ELEM)."""
        key = () if final else tuple(self.ungrouted())
        if key not in self.zeros:
            self.zeros[key] = self.templates(
                self.model, self.phase_compor() if key else self.compor
            )
        return self.zeros[key](quantity)

    def templates(self, model, compor):
        """Function returning zero fields of a quantity shaped by the behaviour on a model."""
        cara = self.common.get("CARA_ELEM")
        if cara is None:
            problem = PhysicalProblem(model, self.common["CHAM_MATER"])
        else:
            problem = PhysicalProblem(model, self.common["CHAM_MATER"], cara)
        problem.computeBehaviourProperty(compor, "NON", 0)
        behaviour = problem.getBehaviourProperty()

        def zero(quantity):
            if cara is None:
                field = FieldOnCellsReal(model, "ELGA", quantity, behaviour)
            else:
                field = FieldOnCellsReal(model, "ELGA", quantity, behaviour, cara)
            field.setValues(0.0)
            return field

        return zero

    def initial_state(self, model, start, phase, fresh):
        """ETAT_INIT of a phase: state of the old groups, zero on the groups born (fresh);
        the zero fields carry the components of the behaviour of the phase."""
        init = {}
        carried = [group for group in self.active if group not in fresh]
        for field, quantity, key in STATE:
            state = self.state.get(field)
            if state is None and not (key == "VARI" and (self.ages or self.flagged)):
                continue
            asse = [_F(GROUP_MA=list(self.active), CHAM_GD=self.zero(quantity))]
            if state is not None and carried:
                asse.append(_F(GROUP_MA=carried, CHAM_GD=state))
            init[key] = CREA_CHAMP(
                TYPE_CHAM="ELGA_" + quantity, OPERATION="ASSE", MODELE=model, ASSE=asse
            )
        if self.ages:
            simple = init["VARI"].toSimpleFieldOnCells()
            cells, cmps, points, subpoints, values = [], [], [], [], []
            for group, age in self.ages.items():
                for cell in self.mesh.getCells(group):
                    if simple.getNumberOfComponentsForSubpointsOfCell(cell) < INST_ORIG:
                        UTMESS("F", "PHASAGE_7", valk=(group, phase))
                    for point in range(simple.getNumberOfPointsOfCell(cell)):
                        for subpoint in range(simple.getNumberOfSubPointsOfCell(cell)):
                            cells.append(cell)
                            cmps.append("V%d" % INST_ORIG)
                            points.append(point)
                            subpoints.append(subpoint)
                            values.append(start - age)
            simple.setValues(cells, cmps, points, subpoints, values)
            init["VARI"] = simple.toFieldOnCells(
                model.getFiniteElementDescriptor(), "RAPH_MECA", "PVARIPR"
            )
        if self.flagged:
            # COQUE_3D born displaced: V1 = 1 makes its elastic large-displacement law
            # measure the strain from the birth (update from the state of the previous step)
            simple = init["VARI"].toSimpleFieldOnCells()
            cells, cmps, points, subpoints, values = [], [], [], [], []
            for group in self.flagged:
                for cell in self.mesh.getCells(group):
                    for point in range(simple.getNumberOfPointsOfCell(cell)):
                        for subpoint in range(simple.getNumberOfSubPointsOfCell(cell)):
                            cells.append(cell)
                            cmps.append("V1")
                            points.append(point)
                            subpoints.append(subpoint)
                            values.append(1.0)
            simple.setValues(cells, cmps, points, subpoints, values)
            init["VARI"] = simple.toFieldOnCells(
                model.getFiniteElementDescriptor(), "RAPH_MECA", "PVARIPR"
            )
        if "STRX" in init and fresh and self.common.get("CARA_ELEM") is not None:
            init["STRX"] = self.oriented(init["STRX"], model, fresh)
        return init

    def oriented(self, strx, model, fresh):
        """State STRX of a phase with, on the beams born (fresh), the angles of their
        orientation (CARA_ELEM), as STAT_NON_LINE initialises them (INI_STRX): the
        large-displacement beams update their frame from them."""
        simple = strx.toSimpleFieldOnCells()
        names = simple.getComponents()
        if not all(cmp in names for cmp in ANGLES):
            return strx
        if self.orientation is None:
            self.orientation = CREA_CHAMP(
                TYPE_CHAM="CART_CAORIE_R",
                OPERATION="EXTR",
                CARA_ELEM=self.common["CARA_ELEM"],
                NOM_CHAM=".CARORIEN",
            )
        orient = self.orientation.toSimpleFieldOnCells(simple)
        index = {cmp: orient.getComponents().index(cmp) for cmp in ANGLES}
        first = names.index(ANGLES[0])
        cells, cmps, points, subpoints, values = [], [], [], [], []
        for group in fresh:
            for cell in self.mesh.getCells(group):
                if not simple.hasValue(cell, first, 0, 0):
                    continue
                for point in range(simple.getNumberOfPointsOfCell(cell)):
                    for subpoint in range(simple.getNumberOfSubPointsOfCell(cell)):
                        for cmp in ANGLES:
                            cells.append(cell)
                            cmps.append(cmp)
                            points.append(point)
                            subpoints.append(subpoint)
                            values.append(orient.getValue(cell, index[cmp], 0, 0))
        if not cells:
            return strx
        simple.setValues(cells, cmps, points, subpoints, values)
        return simple.toFieldOnCells(model.getFiniteElementDescriptor(), "RAPH_MECA", "PSTRXPR")

    def relation(self, group):
        """Relation of the behaviour given on a group of cells (the last occurrence covering
        it)."""
        cells = set(self.mesh.getCells(group))
        relation = None
        for occ in self.compor:
            groups = occ.get("GROUP_MA")
            if groups is None or cells.intersection(
                cell for grp in force_list(groups) for cell in self.mesh.getCells(grp)
            ):
                relation = occ.get("RELATION") or "ELAS"
        return relation

    def displaced(self, group):
        """True when a node of a group has a displacement."""
        values = self.depl.getValues()
        return any(
            values[dof] != 0.0
            for node in self.nodes([group])
            for dof in self.dofs.get(node, {}).values()
        )

    def nodes(self, groups):
        """Nodes of the cells of groups."""
        conn = self.mesh.getConnectivity()
        return {
            node for group in groups for cell in self.mesh.getCells(group) for node in conn[cell]
        }

    def tangent_pose(self, phase):
        """Displacements of the new nodes of the groups born tangent to the structure.

        The new nodes (on no cell active before the phase) of each connected part of these
        cells follow the rigid motion of the node of the structure the part is attached to,
        in small rotations u = u_a + theta_a ^ (x - x_a), in large displacements
        u = u_a + (R(theta_a) - I)(x - x_a), R the finite rotation of the rotation vector
        theta_a; theta = theta_a. A part attached along an edge (several nodes of the
        structure linked by the cells of the part, a shell joined to the previous one)
        follows the mean motion of the edge: x_a, u_a and theta_a are the means over its
        nodes. Attachment nodes in separate groups (a closure between two cantilevers)
        are refused."""
        conn = self.mesh.getConnectivity()
        coor = self.mesh.getCoordinates().getValues()
        old = self.nodes(self.old)
        cells = [cell for group in self.tangent for cell in self.mesh.getCells(group)]
        neighbours = {}
        for cell in cells:
            for node in conn[cell]:
                neighbours.setdefault(node, set()).update(conn[cell])
        values = self.depl.getValues()
        seen = set()
        for start in neighbours:
            if start in old or start in seen:
                continue
            part, attached, stack = set(), set(), [start]
            while stack:
                node = stack.pop()
                if node in part:
                    continue
                part.add(node)
                for other in neighbours[node]:
                    if other in old:
                        attached.add(other)
                    elif other not in part:
                        stack.append(other)
            seen |= part
            if not attached:
                continue
            groups = self.attachment_groups(attached, part, cells, conn)
            if groups > 1:
                UTMESS("F", "PHASAGE_13", valk=phase, vali=groups)
            count = float(len(attached))
            origin = [sum(coor[3 * node + i] for node in attached) / count for i in range(3)]
            disp, rota = [0.0] * 3, [0.0] * 3
            for node in attached:
                dofs = self.dofs[node]
                for i in range(3):
                    disp[i] += (
                        values[dofs[TRANSLATIONS[i]]] / count if TRANSLATIONS[i] in dofs else 0.0
                    )
                    rota[i] += values[dofs[ROTATIONS[i]]] / count if ROTATIONS[i] in dofs else 0.0
            turn = rotation(rota) if self.large else None
            for node in part:
                arm = [coor[3 * node + i] - origin[i] for i in range(3)]
                if turn is None:
                    shift = [
                        rota[1] * arm[2] - rota[2] * arm[1],
                        rota[2] * arm[0] - rota[0] * arm[2],
                        rota[0] * arm[1] - rota[1] * arm[0],
                    ]
                else:
                    shift = [sum(turn[i][j] * arm[j] for j in range(3)) - arm[i] for i in range(3)]
                move = {cmp: disp[i] + shift[i] for i, cmp in enumerate(TRANSLATIONS)}
                move.update({cmp: rota[i] for i, cmp in enumerate(ROTATIONS)})
                for cmp, dof in self.dofs.get(node, {}).items():
                    if cmp in move:
                        values[dof] = move[cmp]
        self.depl.setValues(values)

    @staticmethod
    def attachment_groups(attached, part, cells, conn):
        """Number of groups of the attachment nodes of a part, two of them being linked when
        a cell of the part holds both."""
        link = {node: node for node in attached}

        def root(node):
            while link[node] != node:
                link[node] = link[link[node]]
                node = link[node]
            return node

        for cell in cells:
            nodes = [node for node in conn[cell] if node in link]
            if not nodes or not any(node in part for node in conn[cell]):
                continue
            for node in nodes[1:]:
                link[root(node)] = root(nodes[0])
        return len({root(node) for node in attached})

    def pose(self, born, start, phase):
        """Pose the new nodes and record the instant of their pose and their displacement then.

        The new nodes (on no cell active before the phase) are posed at their design
        position, then those of the groups born tangent follow their attachment node. A
        group activated again after its removal is posed again: its camber refers to its
        last pose."""
        new = self.nodes(born) - self.nodes(self.old)
        values = self.depl.getValues()
        for node in new:
            for dof in self.dofs.get(node, {}).values():
                values[dof] = 0.0
        self.depl.setValues(values)
        if self.tangent:
            self.tangent_pose(phase)
        values = self.depl.getValues()
        for node in new:
            dofs = self.dofs.get(node, {})
            self.posed[node] = (start, {cmp: values[dof] for cmp, dof in dofs.items()})

    def camber(self, occ):
        """Table of the fabrication camber: opposite of the displacement from the pose."""
        insts = sorted(self.depls)
        inst = insts[-1] if occ.get("INST") is None else occ["INST"]
        match = [time for time in insts if abs(time - inst) <= 1.0e-6 * max(1.0, abs(inst))]
        if not match:
            UTMESS("F", "PHASAGE_14", valr=inst)
        values = self.depls[match[0]].getValues()
        coor = self.mesh.getCoordinates().getValues()
        if occ.get("GROUP_NO") is not None:
            nodes = {
                node for group in force_list(occ["GROUP_NO"]) for node in self.mesh.getNodes(group)
            }
        else:
            nodes = set(self.posed)
        nodes = sorted(
            node for node in nodes if node in self.posed and self.posed[node][0] < match[0]
        )
        cmps = [cmp for cmp in COMPONENTS if any(cmp in self.dofs.get(node, {}) for node in nodes)]
        cols = [_F(PARA="NUME_NOEUD", LISTE_I=[node + 1 for node in nodes])]
        for i, name in enumerate(("COOR_X", "COOR_Y", "COOR_Z")):
            cols.append(_F(PARA=name, LISTE_R=[coor[3 * node + i] for node in nodes]))
        cols.append(_F(PARA="INST_POSE", LISTE_R=[self.posed[node][0] for node in nodes]))
        for cmp in cmps:
            column = []
            for node in nodes:
                dof = self.dofs[node].get(cmp)
                column.append(0.0 if dof is None else self.posed[node][1][cmp] - values[dof])
            cols.append(_F(PARA=cmp, LISTE_R=column))
        return CREA_TABLE(LISTE=cols)

    def update(self, phase):
        """Apply the changes of a phase to the active elements, supports and loads."""
        name = phase["NOM"]
        if phase["INST"] <= self.time:
            UTMESS("F", "PHASAGE_1", valk=name, valr=(phase["INST"], self.time))
        born = []
        self.ages = {}
        self.old = list(self.active)
        self.tangent = []
        for occ in force_list(phase.get("ACTIVER") or []):
            for group in force_list(occ["GROUP_MA"]):
                if group in self.active:
                    UTMESS("F", "PHASAGE_2", valk=(group, name))
                if occ.get("AGE") is not None:
                    self.ages[group] = occ["AGE"]
                if occ["POSE"] == "TANGENTE":
                    self.tangent.append(group)
                if self.large and occ["MODELISATION"] in PLATES:
                    UTMESS("F", "PHASAGE_16", valk=(group, occ["MODELISATION"]))
                self.active[group] = occ["MODELISATION"]
                born.append(group)
        for group in force_list(phase.get("DESACTIVER") or []):
            if group not in self.active:
                UTMESS("F", "PHASAGE_3", valk=(group, name))
            del self.active[group]
        if not self.active:
            UTMESS("F", "PHASAGE_4", valk=name)
        imposed = {}
        for occ in force_list(phase.get("BLOQUER") or []):
            comps = {cmp: occ[cmp] for cmp in COMPONENTS if occ.get(cmp) is not None}
            for group in force_list(occ["GROUP_NO"]):
                self.supports.setdefault(group, {}).update(comps)
                imposed.setdefault(group, {}).update(comps)
        for group in force_list(phase.get("LIBERER") or []):
            if group not in self.supports:
                UTMESS("F", "PHASAGE_5", valk=(group, name))
            del self.supports[group]
            imposed.pop(group, None)
        added = []
        for load in force_list(phase.get("CHARGE") or []):
            if load in self.loads:
                UTMESS("F", "PHASAGE_8", valk=(load.getName(), name))
            added.append(load)
        for load in force_list(phase.get("RETIRER") or []):
            if load not in self.loads:
                UTMESS("F", "PHASAGE_9", valk=(load.getName(), name))
            self.loads.remove(load)
        kept = list(self.loads)
        self.loads += added
        stressed = []
        for cable in force_list(phase.get("MISE_EN_TENSION") or []):
            if cable.getName() in self.tendons:
                UTMESS("F", "PHASAGE_10", valk=(cable.getName(), name))
            if self.large:
                UTMESS("F", "PHASAGE_15", valk=cable.getName())
            tendon = self.tendon(cable, name)
            for group in tendon["groups"]:
                if group in self.active:
                    UTMESS("F", "PHASAGE_2", valk=(group, name))
                self.active[group] = "BARRE"
                born.append(group)
            self.tendons[cable.getName()] = tendon
            stressed.append(tendon)
        grouted = []
        for cable in force_list(phase.get("INJECTION") or []):
            tendon = self.tendons.get(cable.getName())
            if tendon is None or tendon["grouted"] or tendon["phase"] == name:
                UTMESS("F", "PHASAGE_11", valk=(cable.getName(), name))
            tendon["grouted"] = True
            grouted.append(tendon)
        return born, imposed, kept, added, stressed, grouted

    def solve(self, phase):
        """Solve one phase and store its instants in the result."""
        name = phase["NOM"]
        born, imposed, kept, added, stressed, grouted = self.update(phase)
        compor = self.phase_compor()
        self.pose(born, self.time, name)
        self.flagged = [
            group
            for group in born
            if self.large
            and self.active.get(group) == "COQUE_3D"
            and self.relation(group) == "ELAS"
            and self.displaced(group)
        ]
        groups = {}
        for group, modelisation in self.active.items():
            groups.setdefault(modelisation, []).append(group)
        model = AFFE_MODELE(
            MAILLAGE=self.mesh,
            AFFE=[
                _F(GROUP_MA=grps, PHENOMENE="MECANIQUE", MODELISATION=modelisation)
                for modelisation, grps in groups.items()
            ],
        )
        numbering = NUME_DDL(MODELE=model)
        start, end = self.time, phase["INST"]
        if phase.get("LIST_INST") is not None:
            inside = [inst for inst in phase["LIST_INST"].getValues() if start < inst < end]
            times = DEFI_LIST_REEL(VALE=[start] + inside + [end])
        else:
            times = DEFI_LIST_REEL(DEBUT=start, INTERVALLE=_F(JUSQU_A=end, NOMBRE=phase["NOMBRE"]))
        ramp = DEFI_FONCTION(
            NOM_PARA="INST",
            VALE=(start, 0.0, end, 1.0),
            PROL_GAUCHE="CONSTANT",
            PROL_DROITE="CONSTANT",
        )
        excit = []
        current = None
        if self.large:
            # large displacements: the phase starts from the cumulated displacement
            current = CREA_CHAMP(
                TYPE_CHAM="NOEU_DEPL_R",
                OPERATION="ASSE",
                MODELE=model,
                NUME_DDL=numbering,
                ASSE=_F(TOUT="OUI", CHAM_GD=self.depl),
            )
        held = [
            _F(GROUP_NO=group, **{cmp: 0.0 for cmp in comps})
            for group, comps in self.supports.items()
            if group not in imposed
        ]
        held += [
            _F(GROUP_NO=group, **{cmp: 0.0 for cmp in comps if cmp not in imposed[group]})
            for group, comps in self.supports.items()
            if group in imposed and set(comps) - set(imposed[group])
        ]
        if self.large:
            if self.supports:
                excit.append(_F(CHARGE=self.held(model, current, imposed, start, end)))
        elif held:
            excit.append(_F(CHARGE=AFFE_CHAR_CINE(MODELE=model, MECA_IMPO=held)))
        if imposed and not self.large:
            moved = AFFE_CHAR_CINE(
                MODELE=model,
                MECA_IMPO=[_F(GROUP_NO=group, **comps) for group, comps in imposed.items()],
            )
            excit.append(_F(CHARGE=moved, FONC_MULT=ramp))
        for load in kept:
            excit.append(_F(CHARGE=self.phase_load(load, model, numbering, name)))
        for load in added:
            excit.append(_F(CHARGE=self.phase_load(load, model, numbering, name), FONC_MULT=ramp))
        # tendons: kinematic relations to the concrete from their stressing on; until the
        # injection, the forces of their tension (ramped in the phase of the stressing);
        # at the injection, the tension becomes the initial stress of the cable (SIGM_BPEL)
        bonds = [
            _F(CABLE_BP=tendon["cable"], SIGM_BPEL="NON", RELA_CINE="OUI")
            for tendon in self.tendons.values()
            if tendon not in grouted
        ]
        if bonds:
            excit.append(_F(CHARGE=AFFE_CHAR_MECA(MODELE=model, RELA_CINE_BP=bonds)))
        if grouted:
            bonds = [
                _F(CABLE_BP=tendon["cable"], SIGM_BPEL="OUI", RELA_CINE="OUI") for tendon in grouted
            ]
            excit.append(_F(CHARGE=AFFE_CHAR_MECA(MODELE=model, RELA_CINE_BP=bonds)))
        for cable, tendon in self.tendons.items():
            if tendon["grouted"]:
                continue
            load = self.phase_vector(tendon["vector"], cable, model, numbering, name)
            if tendon in stressed:
                excit.append(_F(CHARGE=load, FONC_MULT=ramp))
            else:
                excit.append(_F(CHARGE=load))
        snl = dict(
            MODELE=model,
            EXCIT=excit,
            COMPORTEMENT=self.active_compor(compor),
            INCREMENT=_F(LIST_INST=times),
            **self.common,
            **self.solver,
        )
        moving = any(value != 0.0 for comps in imposed.values() for value in comps.values())
        if not (kept or added or moving or self.tendons or self.state):
            # nothing loads the phase: the relative residual is undefined, the absolute
            # one is used (the solution is zero)
            conv = {}
            if self.solver.get("CONVERGENCE"):
                conv = {key: value for key, value in self.solver["CONVERGENCE"][0].items()}
            conv.pop("RESI_GLOB_RELA", None)
            conv.setdefault("RESI_GLOB_MAXI", 1.0e-6)
            snl["CONVERGENCE"] = _F(**conv)
        init = self.initial_state(model, start, name, set(born))
        if self.large:
            init["DEPL"] = current
        if init:
            snl["ETAT_INIT"] = _F(**init)
        MasquerAlarme("MECANONLINE5_74")
        res = STAT_NON_LINE(**snl)
        res = CALC_CHAMP(reuse=res, RESULTAT=res, FORCE="REAC_NODA")
        RetablirAlarme("MECANONLINE5_74")
        base = self.depl
        undo = []
        if current is not None:
            # large displacements: the result holds the displacement from the start
            undo = [_F(TOUT="OUI", CHAM_GD=current, CUMUL="OUI", COEF_R=-1.0)]
        fields = [item for item in STATE if item[0] in res.getFieldsNames()]
        # the state is kept in the shape of the behaviour given (zero in the ungrouted
        # tendons, whose behaviour SANS has no state)
        for index in res.getIndexes()[1:]:
            inst = res.getTime(index)
            depl = CREA_CHAMP(
                TYPE_CHAM="NOEU_DEPL_R",
                OPERATION="ASSE",
                MODELE=self.model,
                NUME_DDL=self.numbering,
                ASSE=[
                    _F(TOUT="OUI", CHAM_GD=base, CUMUL="OUI", COEF_R=1.0),
                    _F(TOUT="OUI", CHAM_GD=res.getField("DEPL", index), CUMUL="OUI", COEF_R=1.0),
                ]
                + undo,
            )
            state = {}
            for field, quantity, _ in fields:
                state[field] = CREA_CHAMP(
                    TYPE_CHAM="ELGA_" + quantity,
                    OPERATION="ASSE",
                    MODELE=self.model,
                    ASSE=(
                        _F(TOUT="OUI", CHAM_GD=self.zero(quantity, final=True)),
                        _F(GROUP_MA=list(self.active), CHAM_GD=res.getField(field, index)),
                    ),
                )
            reac = CREA_CHAMP(
                TYPE_CHAM="NOEU_DEPL_R",
                OPERATION="ASSE",
                MODELE=self.model,
                NUME_DDL=self.numbering,
                ASSE=(
                    _F(TOUT="OUI", CHAM_GD=FieldOnNodesReal(self.numbering)),
                    _F(TOUT="OUI", CHAM_GD=res.getField("REAC_NODA", index)),
                ),
            )
            self.store(inst, depl, state, reac)
            self.depls[inst] = depl
            self.depl, self.state = depl, state
        self.time = end

    def held(self, model, current, imposed, start, end):
        """Supports of a phase in large displacements: the components blocked hold the
        position of their nodes at the start of the phase, those given in BLOQUER move by
        the value given over the phase (AFFE_CHAR_CINE/EVOL_IMPO, interpolated in time)."""

        def names(comps):
            return [cmp for cmp in COMPONENTS if cmp in comps]

        asse = [
            _F(GROUP_NO=group, CHAM_GD=current, NOM_CMP=names(comps))
            for group, comps in self.supports.items()
        ]
        begin = CREA_CHAMP(TYPE_CHAM="NOEU_DEPL_R", OPERATION="ASSE", MODELE=model, ASSE=asse)
        final = begin
        if imposed:
            step = CREA_CHAMP(
                TYPE_CHAM="NOEU_DEPL_R",
                OPERATION="AFFE",
                MODELE=model,
                AFFE=[
                    _F(
                        GROUP_NO=group,
                        NOM_CMP=names(comps),
                        VALE=[comps[cmp] for cmp in names(comps)],
                    )
                    for group, comps in imposed.items()
                ],
            )
            asse += [
                _F(GROUP_NO=group, CHAM_GD=step, NOM_CMP=names(comps), CUMUL="OUI")
                for group, comps in imposed.items()
            ]
            final = CREA_CHAMP(TYPE_CHAM="NOEU_DEPL_R", OPERATION="ASSE", MODELE=model, ASSE=asse)
        evol = CREA_RESU(
            OPERATION="AFFE",
            TYPE_RESU="EVOL_NOLI",
            AFFE=(
                _F(NOM_CHAM="DEPL", CHAM_GD=begin, INST=start, MODELE=model),
                _F(NOM_CHAM="DEPL", CHAM_GD=final, INST=end, MODELE=model),
            ),
        )
        return AFFE_CHAR_CINE(MODELE=model, EVOL_IMPO=evol)

    def store(self, inst, depl, state, reac):
        """Add an instant to the result on the complete model."""
        fields = [("DEPL", depl), ("REAC_NODA", reac)] + list(state.items())
        affe = [
            _F(NOM_CHAM=field, CHAM_GD=value, INST=inst, MODELE=self.model, **self.common)
            for field, value in fields
        ]
        kwargs = dict(OPERATION="AFFE", TYPE_RESU="EVOL_NOLI", COMPORTEMENT=self.compor, AFFE=affe)
        if self.result is None:
            self.result = CREA_RESU(**kwargs)
        else:
            self.result = CREA_RESU(reuse=self.result, RESULTAT=self.result, **kwargs)


def phases_with_changes(args):
    """Phases of the command, each with its occurrences of ACTIVER and BLOQUER.

    Arguments:
        args (dict): Keywords of the command.

    Returns:
        list[dict]: Keywords of the phases, in their order.
    """
    phases = [dict(phase) for phase in force_list(args["PHASE"])]
    by_name = {}
    for phase in phases:
        if phase["NOM"] in by_name:
            UTMESS("F", "PHASAGE_17", valk=phase["NOM"])
        by_name[phase["NOM"]] = phase
    for keyword in ("ACTIVER", "BLOQUER"):
        for occ in force_list(args.get(keyword) or []):
            if occ["PHASE"] not in by_name:
                UTMESS("F", "PHASAGE_18", valk=(keyword, occ["PHASE"]))
            by_name[occ["PHASE"]].setdefault(keyword, []).append(occ)
    return phases


def calc_phasage_ops(self, **args):
    """Execute the command."""
    phasing = Phasing(args)
    for phase in phases_with_changes(args):
        phasing.solve(phase)
    if args.get("CONTRE_FLECHE"):
        occ = force_list(args["CONTRE_FLECHE"])[0]
        self.register_result(phasing.camber(occ), occ["TABLE"])
    return phasing.result
