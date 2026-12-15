! --------------------------------------------------------------------
! Copyright (C) 2026 - Anas Hafid
! This file is part of a modified version of code_aster.
!
! code_aster is free software: you can redistribute it and/or modify
! it under the terms of the GNU General Public License as published by
! the Free Software Foundation, either version 3 of the License, or
! (at your option) any later version.
!
! code_aster is distributed in the hope that it will be useful,
! but WITHOUT ANY WARRANTY; without even the implied warranty of
! MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
! GNU General Public License for more details.
!
! You should have received a copy of the GNU General Public License
! along with code_aster.  If not, see <http://www.gnu.org/licenses/>.
! --------------------------------------------------------------------
!
! Linearisation about an equilibrium state of a nonlinear result
! (STAT_NON_LINE): the state (DEPL, SIEF_ELGA, VARI_ELGA, STRX_ELGA) is read
! from the result and the elementary computations are those of the Newton
! algorithm, with the inputs set as merimp does for STAT_NON_LINE:
!
!   - RIGI_MECA_TANG with a zero increment: the consistent tangent stiffness
!     at the state (prediction matrix of STAT_NON_LINE, geometric stiffness
!     of the beams and cables included under GROT_GDEP);
!   - RAPH_MECA with an increment du: the internal forces at u + du, from
!     which the linearised stress increments are taken by central difference.
!
module tangent_module
    use coorSyst_module, only: setOrieFields
    implicit none
    private
#include "asterf_types.h"
#include "jeveux.h"
#include "asterfort/assert.h"
#include "asterfort/calcul.h"
#include "asterfort/carces.h"
#include "asterfort/cesexi.h"
#include "asterfort/cesvar.h"
#include "asterfort/copisd.h"
#include "asterfort/detrsd.h"
#include "asterfort/dismoi.h"
#include "asterfort/exisd.h"
#include "asterfort/getvid.h"
#include "asterfort/getvis.h"
#include "asterfort/getvr8.h"
#include "asterfort/jedetr.h"
#include "asterfort/jeexin.h"
#include "asterfort/jelira.h"
#include "asterfort/jenuno.h"
#include "asterfort/jeveuo.h"
#include "asterfort/jexnum.h"
#include "asterfort/mecact.h"
#include "asterfort/megeom.h"
#include "asterfort/memare.h"
#include "asterfort/nmdorc.h"
#include "asterfort/nmiret.h"
#include "asterfort/rcmfmc.h"
#include "asterfort/reajre.h"
#include "asterfort/redetr.h"
#include "asterfort/rs_getlast.h"
#include "asterfort/rsadpa.h"
#include "asterfort/rsexch.h"
#include "asterfort/rslesd.h"
#include "asterfort/rsorac.h"
#include "asterfort/setStructFields.h"
#include "asterfort/utmess.h"
#include "asterfort/vrcins.h"
#include "asterfort/vrcref.h"
#include "asterfort/vtzero.h"
#include "asterfort/Behaviour_type.h"
!
    public :: tang_state_t, tang_state_read, tang_elem, tang_check_matr, tang_incr_shell
!
    type tang_state_t
        character(len=8) :: model = ' ', chmat = ' ', cara = ' '
        character(len=24) :: mateco = ' '
        integer(kind=8) :: index = 0
        real(kind=8) :: time = 0.d0
        character(len=19) :: disp = ' ', sigm = ' ', vari = ' ', strx = ' '
        character(len=19) :: compor = '&&TANGENT.COMPOR'
        character(len=24) :: carcri = '&&TANGENT.CARCRI'
        character(len=24) :: multcomp = '&&TANGENT.MULCOM'
    end type tang_state_t
!
contains
!
! --------------------------------------------------------------------------------------------------
! State of the nonlinear result resu: the storage index given by INST or
! NUME_ORDRE under the factor keyword fact (' ' for the simple keywords),
! the last one otherwise; model, material and characteristics stored with
! it; the fields of the state; the behaviour of the keyword COMPORTEMENT.
! --------------------------------------------------------------------------------------------------
    subroutine tang_state_read(resu, fact, st)
        character(len=8), intent(in) :: resu
        character(len=*), intent(in) :: fact
        type(tang_state_t), intent(inout) :: st
!
        integer(kind=8) :: n, iocc, nbtrou, jinst, iret, tord(1)
        real(kind=8) :: inst
        character(len=8) :: k8b
        complex(kind=8) :: c16b
!
        iocc = 0
        if (fact .ne. ' ') iocc = 1
        st%index = -1
        call getvr8(fact, 'INST', iocc=iocc, scal=inst, nbret=n)
        if (n .eq. 1) then
            call rsorac(resu, 'INST', 0_8, inst, k8b, c16b, 1.d-6, 'RELATIF', tord, 1_8, &
                        nbtrou)
            if (nbtrou .ne. 1) call utmess('F', 'TANGENT_3', sr=inst)
            st%index = tord(1)
        end if
        call getvis(fact, 'NUME_ORDRE', iocc=iocc, scal=st%index, nbret=n)
        if (st%index .lt. 0) call rs_getlast(resu, st%index)
!
        call rslesd(resu, st%index, model_=st%model, materi_=st%chmat, cara_elem_=st%cara)
        ASSERT(st%model .ne. ' ')
        if (st%chmat .eq. ' ') call utmess('F', 'TANGENT_4')
        call rcmfmc(st%chmat, st%mateco, l_ther_=ASTER_FALSE)
        call rsadpa(resu, 'L', 1_8, 'INST', st%index, 0_8, sjv=jinst)
        st%time = zr(jinst)
!
        call rsexch(' ', resu, 'DEPL', st%index, st%disp, iret)
        if (iret .ne. 0) call utmess('F', 'TANGENT_2')
        call rsexch(' ', resu, 'SIEF_ELGA', st%index, st%sigm, iret)
        if (iret .ne. 0) call utmess('F', 'TANGENT_5', sk='SIEF_ELGA')
        call rsexch(' ', resu, 'VARI_ELGA', st%index, st%vari, iret)
        if (iret .ne. 0) call utmess('F', 'TANGENT_5', sk='VARI_ELGA')
        call rsexch(' ', resu, 'STRX_ELGA', st%index, st%strx, iret)
        if (iret .ne. 0) st%strx = ' '
!
        call nmdorc(st%model, st%chmat, ASTER_TRUE, st%compor, st%carcri, st%multcomp)
    end subroutine tang_state_read
!
! --------------------------------------------------------------------------------------------------
! Elementary computation about the state st with the displacement increment
! dincr (a field of the numbering of st%disp):
!   option = 'RIGI_MECA_TANG': tangent matrices in the matr_elem merigi;
!   option = 'RAPH_MECA': stresses sigp (SIEF_ELGA) at u + dincr.
! --------------------------------------------------------------------------------------------------
    subroutine tang_elem(st, option, dincr, merigi, sigp)
        type(tang_state_t), intent(in) :: st
        character(len=*), intent(in) :: option
        character(len=19), intent(in) :: dincr
        character(len=*), intent(in) :: merigi, sigp
!
        integer(kind=8), parameter :: nbinmx = 60, nboumx = 10
        character(len=8) :: lpain(nbinmx), lpaout(nboumx)
        character(len=19) :: lchin(nbinmx), lchout(nboumx)
        character(len=19), parameter :: chvarc = '&&TANGENT.VARC', chvref = '&&TANGENT.VREF'
        character(len=19), parameter :: chtime = '&&TANGENT.INST', varip = '&&TANGENT.VARIP'
        character(len=19), parameter :: strxp = '&&TANGENT.STRXP', variit = '&&TANGENT.VARIIT'
        character(len=19), parameter :: strxit = '&&TANGENT.STRXIT', codret = '&&TANGENT.CODRET'
        character(len=19), parameter :: vectu = '&&TANGENT.VECTU', copred = '&&TANGENT.COPRED'
        character(len=19), parameter :: sigpre = '&&TANGENT.SIGPRE'
        character(len=19), parameter :: caco3d = '&&TANGENT.CACO3D'
        character(len=24) :: ligrel, chgeom
        character(len=2) :: codvrc
        integer(kind=8) :: nbin, nbout, iret, imats, imatn
        aster_logical :: tabret(0:10), lmatr
!
        lmatr = option .eq. 'RIGI_MECA_TANG'
        ASSERT(lmatr .or. option .eq. 'RAPH_MECA')
        call dismoi('NOM_LIGREL', st%model, 'MODELE', repk=ligrel)
!
! ----- Inputs (as merimp for STAT_NON_LINE, without the dynamic fields)
        call megeom(st%model, chgeom)
        call detrsd('CHAMP_GD', chvarc)
        call vrcins(st%model, st%chmat, st%cara, st%time, chvarc, codvrc)
        call detrsd('CHAMP_GD', chvref)
        call vrcref(st%model, st%chmat, st%cara, chvref)
        call detrsd('CHAMP_GD', chtime)
        call mecact('V', chtime, 'MODELE', ligrel, 'INST_R', ncmp=1_8, nomcmp='INST', &
                    sr=st%time)
        call detrsd('CHAMP_GD', variit)
        call copisd('CHAMP_GD', 'V', st%vari, variit)
        call detrsd('CHAMP_GD', strxit)
        if (st%strx .ne. ' ') then
            call copisd('CHAMP_GD', 'V', st%strx, strxit)
            call vtzero(strxit, 'CHAM_ELEM')
        end if
        call exisd('CHAM_ELEM_S', st%compor, iret)
        if (iret .eq. 0) call cesvar(st%cara, st%compor, ligrel, st%compor)
!
        lpain = ' '
        lchin = ' '
        lpain(1) = 'PGEOMER'
        lchin(1) = chgeom(1:19)
        lpain(2) = 'PMATERC'
        lchin(2) = st%mateco(1:19)
        lpain(3) = 'PCONTMR'
        lchin(3) = st%sigm
        lpain(4) = 'PVARIMR'
        lchin(4) = st%vari
        lpain(5) = 'PCOMPOR'
        lchin(5) = st%compor
        lpain(6) = 'PDEPLMR'
        lchin(6) = st%disp
        lpain(7) = 'PDEPLPR'
        lchin(7) = dincr
        lpain(8) = 'PINSTMR'
        lchin(8) = chtime
        lpain(9) = 'PINSTPR'
        lchin(9) = chtime
        lpain(10) = 'PCARCRI'
        lchin(10) = st%carcri(1:19)
        lpain(11) = 'PDDEPLA'
        lchin(11) = dincr
        lpain(12) = 'PVARIMP'
        lchin(12) = variit
        lpain(13) = 'PVARCMR'
        lchin(13) = chvarc
        lpain(14) = 'PVARCPR'
        lchin(14) = chvarc
        lpain(15) = 'PVARCRR'
        lchin(15) = chvref
        lpain(16) = 'PCACO3D'
        lchin(16) = caco3d
        lpain(17) = 'PSTRXMR'
        lchin(17) = st%strx
        lpain(18) = 'PSTRXMP'
        lchin(18) = strxit
        lpain(19) = 'PMULCOM'
        lchin(19) = st%multcomp(1:19)
        nbin = 19
        call setStructFields(st%cara, nbinmx, lchin, lpain, nbin)
        call setOrieFields(nbinmx, lpain, lchin, nbin, st%cara, st%chmat)
        ASSERT(nbin .le. nbinmx)
!
! ----- Outputs
        call detrsd('CHAMP_GD', varip)
        call copisd('CHAM_ELEM_S', 'V', st%compor, varip)
        lpaout = ' '
        lchout = ' '
        lpaout(1) = 'PVARIPR'
        lchout(1) = varip
        lpaout(2) = 'PCACO3D'
        lchout(2) = caco3d
        lpaout(3) = 'PSTRXPR'
        lchout(3) = strxp
        lpaout(4) = 'PVECTUR'
        lchout(4) = vectu
        lpaout(5) = 'PCODRET'
        lchout(5) = codret
        nbout = 5
        if (lmatr) then
            call detrsd('MATR_ELEM', merigi)
            call memare('V', merigi, st%model, 'RIGI_MECA')
            call reajre(merigi, ' ', 'V')
            nbout = nbout+1
            lpaout(nbout) = 'PMATUUR'
            lchout(nbout) = merigi(1:15)//'.M01'
            imats = nbout
            nbout = nbout+1
            lpaout(nbout) = 'PMATUNS'
            lchout(nbout) = merigi(1:15)//'.M02'
            imatn = nbout
            nbout = nbout+1
            lpaout(nbout) = 'PCOPRED'
            lchout(nbout) = copred
            nbout = nbout+1
            lpaout(nbout) = 'PCONTPR'
            lchout(nbout) = sigpre
            call copisd('CHAM_ELEM_S', 'V', st%compor, sigpre)
        else
            call detrsd('CHAMP_GD', sigp)
            call copisd('CHAM_ELEM_S', 'V', st%compor, sigp)
            nbout = nbout+1
            lpaout(nbout) = 'PCONTPR'
            lchout(nbout) = sigp
        end if
        ASSERT(nbout .le. nboumx)
!
        call calcul('S', option, ligrel, nbin, lchin, lpain, nbout, lchout, lpaout, 'V', 'NON')
!
        call nmiret(codret, tabret)
        if (tabret(0)) call utmess('F', 'TANGENT_1')
        if (lmatr) then
            call reajre(merigi, lchout(imats), 'V')
            call reajre(merigi, lchout(imatn), 'V')
            call redetr(merigi)
        end if
        call detrsd('CHAMP_GD', varip)
        call detrsd('CHAMP_GD', strxp)
        call detrsd('CHAMP_GD', vectu)
        call detrsd('CHAMP_GD', codret)
        call detrsd('CHAMP_GD', copred)
        call detrsd('CHAMP_GD', sigpre)
    end subroutine tang_elem
!
! --------------------------------------------------------------------------------------------------
! Refuse the plates of the DKT family (DKT, DST, Q4G: te0031) under GROT_GDEP: their tangent
! matrix in the updated frame carries no geometric stiffness (the membrane forces do not stiffen
! the deflection), so that the influences computed with it would be those of the plate without
! its membrane forces.
! --------------------------------------------------------------------------------------------------
    subroutine tang_check_matr(st)
        type(tang_state_t), intent(in) :: st
!
        character(len=19), parameter :: cesco = '&&TANGENT.COMPOR_S'
        character(len=24) :: ligrel
        character(len=16) :: nomte
        integer(kind=8) :: nbCell, iCell, iret, iad, jcd, jcl
        integer(kind=8), pointer :: tyfe(:) => null()
        character(len=16), pointer :: vco(:) => null()
!
        call dismoi('NOM_LIGREL', st%model, 'MODELE', repk=ligrel)
        call jeveuo(ligrel(1:19)//'.TYFE', 'L', vi=tyfe)
        nbCell = size(tyfe)
        call carces(st%compor, 'ELEM', ' ', 'V', cesco, 'A', iret)
        call jeveuo(cesco//'.CESD', 'L', jcd)
        call jeveuo(cesco//'.CESL', 'L', jcl)
        call jeveuo(cesco//'.CESV', 'L', vk16=vco)
        do iCell = 1, nbCell
            if (tyfe(iCell) .le. 0) cycle
            call jenuno(jexnum('&CATA.TE.NOMTE', tyfe(iCell)), nomte)
            if (nomte .ne. 'MEDKTR3' .and. nomte .ne. 'MEDKQU4' .and. &
                nomte .ne. 'MEDSTR3' .and. nomte .ne. 'MEDSQU4' .and. &
                nomte .ne. 'MEQ4QU4' .and. nomte .ne. 'MET3TR3') cycle
            call cesexi('C', jcd, jcl, iCell, 1_8, 1_8, int(DEFO, 8), iad)
            if (iad .le. 0) cycle
            if (vco(iad) .eq. 'GROT_GDEP') then
                call detrsd('CHAM_ELEM_S', cesco)
                call utmess('F', 'TANGENT_7', sk=nomte)
            end if
        end do
        call detrsd('CHAM_ELEM_S', cesco)
    end subroutine tang_check_matr
!
! --------------------------------------------------------------------------------------------------
! Increment field seen by the elements: a copy dshell of the increment dincr in which the
! rotations of the nodes of the COQUE_3D cells computed in GROT_GDEP are total (state +
! increment). Under GROT_GDEP, those cells (vdgnlr, vdpnlr) take the rotation of the end
! configuration from the increment field alone, the translations from the sum of the two
! fields, as the nonlinear operators of code_aster hand them over. A node of those cells
! shared with a cell of another kind, whose computation would read the total rotation as an
! increment, is refused.
! --------------------------------------------------------------------------------------------------
    subroutine tang_incr_shell(st, dincr, dshell)
        type(tang_state_t), intent(in) :: st
        character(len=19), intent(in) :: dincr, dshell
!
        character(len=19), parameter :: cesco = '&&TANGENT.COMPOR_S'
        character(len=24) :: ligrel
        character(len=19) :: nueq
        character(len=8) :: mesh
        character(len=16) :: nomte
        integer(kind=8) :: nbCell, iCell, iret, iad, jcd, jcl, nbNode, nno, ino, neq, ieq
        integer(kind=8) :: nbShell, icmp
        real(kind=8), allocatable :: rota(:, :)
        integer(kind=8), pointer :: tyfe(:) => null(), conn(:) => null(), deeq(:) => null()
        integer(kind=8), allocatable :: mark(:)
        character(len=16), pointer :: vco(:) => null()
        real(kind=8), pointer :: vdisp(:) => null(), vsh(:) => null()
        aster_logical :: lShell
!
        call detrsd('CHAMP_GD', dshell)
        call copisd('CHAMP_GD', 'V', dincr, dshell)
        call dismoi('NOM_LIGREL', st%model, 'MODELE', repk=ligrel)
        call dismoi('NOM_MAILLA', st%model, 'MODELE', repk=mesh)
        call dismoi('NB_NO_MAILLA', mesh, 'MAILLAGE', repi=nbNode)
        call jeveuo(ligrel(1:19)//'.TYFE', 'L', vi=tyfe)
        nbCell = size(tyfe)
        call carces(st%compor, 'ELEM', ' ', 'V', cesco, 'A', iret)
        call jeveuo(cesco//'.CESD', 'L', jcd)
        call jeveuo(cesco//'.CESL', 'L', jcl)
        call jeveuo(cesco//'.CESV', 'L', vk16=vco)
!
! ----- mark = 1: node of a shell cell of that kind; 2: node of another cell as well
        allocate (mark(nbNode))
        mark = 0
        nbShell = 0
        do iCell = 1, nbCell
            if (tyfe(iCell) .le. 0) cycle
            lShell = shell_cell(iCell)
            if (.not. lShell) cycle
            nbShell = nbShell+1
            call jeveuo(jexnum(mesh//'.CONNEX', iCell), 'L', vi=conn)
            call jelira(jexnum(mesh//'.CONNEX', iCell), 'LONMAX', nno)
            mark(conn(1:nno)) = 1
        end do
        if (nbShell .gt. 0) then
            do iCell = 1, nbCell
                if (tyfe(iCell) .le. 0) cycle
                if (shell_cell(iCell)) cycle
                call jenuno(jexnum('&CATA.TE.NOMTE', tyfe(iCell)), nomte)
                if (nomte .eq. 'MEBOCQ3') cycle
                call jeveuo(jexnum(mesh//'.CONNEX', iCell), 'L', vi=conn)
                call jelira(jexnum(mesh//'.CONNEX', iCell), 'LONMAX', nno)
                do ino = 1, nno
                    if (mark(conn(ino)) .ne. 0) then
                        deallocate (mark)
                        call detrsd('CHAM_ELEM_S', cesco)
                        call utmess('F', 'TANGENT_8', sk=nomte)
                    end if
                end do
            end do
!
! --------- Total rotations at the marked nodes
!           (the two fields may have different numberings)
            allocate (rota(3, nbNode))
            rota = 0.d0
            call dismoi('NUME_EQUA', st%disp, 'CHAM_NO', repk=nueq)
            call jeveuo(nueq//'.DEEQ', 'L', vi=deeq)
            call jeveuo(st%disp//'.VALE', 'L', vr=vdisp)
            neq = size(vdisp)
            do ieq = 1, neq
                ino = deeq(2*(ieq-1)+1)
                icmp = deeq(2*(ieq-1)+2)
                if (ino .le. 0 .or. icmp .lt. 4 .or. icmp .gt. 6) cycle
                rota(icmp-3, ino) = vdisp(ieq)
            end do
            call dismoi('NUME_EQUA', dshell, 'CHAM_NO', repk=nueq)
            call jeveuo(nueq//'.DEEQ', 'L', vi=deeq)
            call jeveuo(dshell//'.VALE', 'E', vr=vsh)
            neq = size(vsh)
            do ieq = 1, neq
                ino = deeq(2*(ieq-1)+1)
                icmp = deeq(2*(ieq-1)+2)
                if (ino .le. 0 .or. icmp .lt. 4 .or. icmp .gt. 6) cycle
                if (mark(ino) .eq. 1) vsh(ieq) = vsh(ieq)+rota(icmp-3, ino)
            end do
            deallocate (rota)
        end if
        deallocate (mark)
        call detrsd('CHAM_ELEM_S', cesco)
!
    contains
!
        function shell_cell(iCell) result(lsh)
            integer(kind=8), intent(in) :: iCell
            aster_logical :: lsh
            character(len=16) :: nomte_
            integer(kind=8) :: iadd
!
            lsh = ASTER_FALSE
            call jenuno(jexnum('&CATA.TE.NOMTE', tyfe(iCell)), nomte_)
            if (nomte_ .ne. 'MEC3QU9H' .and. nomte_ .ne. 'MEC3TR7H') return
            call cesexi('C', jcd, jcl, iCell, 1_8, 1_8, int(DEFO, 8), iadd)
            if (iadd .le. 0) return
            lsh = vco(iadd) .eq. 'GROT_GDEP'
        end function shell_cell
    end subroutine tang_incr_shell
!
end module tangent_module
