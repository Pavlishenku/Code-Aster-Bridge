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
subroutine surfef(raide, chmat, carael, grno, dire, resu)
!
    use shell_effect_module, only: effect_t, eff_read, eff_efge, eff_cut
    implicit none
#include "asterf_types.h"
#include "jeveux.h"
#include "asterc/getfac.h"
#include "asterfort/cresol.h"
#include "asterfort/detrsd.h"
#include "asterfort/dismoi.h"
#include "asterfort/getvtx.h"
#include "asterfort/int_to_char8.h"
#include "asterfort/jeexin.h"
#include "asterfort/jelira.h"
#include "asterfort/jeveuo.h"
#include "asterfort/jexnom.h"
#include "asterfort/mrmult.h"
#include "asterfort/mtcopy.h"
#include "asterfort/mtdefs.h"
#include "asterfort/mtdscr.h"
#include "asterfort/posddl.h"
#include "asterfort/preres.h"
#include "asterfort/resoud.h"
#include "asterfort/tbajli.h"
#include "asterfort/tbajpa.h"
#include "asterfort/tbcrsd.h"
#include "asterfort/titre.h"
#include "asterfort/utmess.h"
#include "asterfort/vtcrem.h"
!
    character(len=19), intent(in) :: raide
    character(len=8), intent(in) :: chmat, carael, resu
    character(len=24), intent(in) :: grno
    real(kind=8), intent(in) :: dire(3)
!
! ----------------------------------------------------------------------
!
!     CALC_SURF_INFL, EFFET: influence surfaces of given effects by the
!     adjoint solution (Betti)
!
!     An effect Q = g.u under a unit force F(p) on the node p is
!     g.K^-1 F(p) = a.F(p), a = K^-1 g: one solution per effect instead of
!     one per node of the grid. g is a unit force for a displacement, K e
!     for a reaction (Q = a.F - e.F, as linfmb), and comes from
!     shell_effect_module for the forces and stresses of the elements.
!
!     Table: INST (rank of the node in the group, the abscissa CALC_TRAFIC
!     expects), ABSC (cumulated chords along the group), COOR_X, COOR_Y,
!     COOR_Z and one column per effect.
!
! ----------------------------------------------------------------------
!
    integer(kind=8) :: neq, neff, ie, k, i, nbret, iret, ino, nbno, ieq, lmatr, jrefa, nun
    character(len=8) :: model, mesh, nn
    character(len=14) :: nume
    character(len=16) :: nomcmp, opt
    character(len=19) :: raidfa, matpre, solveu, vcine
    character(len=24) :: grp, kval(2)
    character(len=8), parameter :: cmpd(6) = (/'DX      ', 'DY      ', 'DZ      ', &
                                               'DRX     ', 'DRY     ', 'DRZ     '/)
    character(len=16), allocatable :: nomeff(:), nomch(:), nompar(:)
    character(len=3), allocatable :: typpar(:)
    integer(kind=8), allocatable :: ieqr(:)
    integer(kind=8), pointer :: gnod(:) => null(), deeq(:) => null()
    real(kind=8), pointer :: coor(:) => null(), vcin(:) => null()
    real(kind=8), allocatable :: sol(:, :), wrk(:), rv(:)
    type(effect_t), allocatable :: eff(:)
    integer(kind=8) :: vi(1)
    complex(kind=8) :: vc(1)
    character(len=8) :: vk(1)
!
    vc(1) = dcmplx(0.d0, 0.d0)
    vk(1) = ' '
    vi(1) = 0
    if (chmat .eq. ' ' .or. carael .eq. ' ') call utmess('F', 'LIGNEINFL_23')
    call dismoi('NOM_MAILLA', raide, 'MATR_ASSE', repk=mesh)
    call dismoi('NOM_NUME_DDL', raide, 'MATR_ASSE', repk=nume)
    call dismoi('NB_EQUA', raide, 'MATR_ASSE', repi=neq)
    call dismoi('NOM_MODELE', raide, 'MATR_ASSE', repk=model)
    call dismoi('SUR_OPTION', raide, 'MATR_ASSE', repk=opt)
    call jeveuo(nume//'.NUME.DEEQ', 'L', vi=deeq)
    call jeveuo(mesh//'.COORDO    .VALE', 'L', vr=coor)
!
    call getfac('EFFET', neff)
    allocate (nomeff(neff), nomch(neff), ieqr(neff), eff(neff), sol(neq, neff), wrk(neq))
    sol = 0.d0
    ieqr = 0
    call mtdscr(raide)
    call jeveuo(raide//'.&INT', 'L', lmatr)
    do ie = 1, neff
        call getvtx('EFFET', 'NOM', iocc=ie, scal=nomeff(ie), nbret=nbret)
        call getvtx('EFFET', 'NOM_CHAM', iocc=ie, scal=nomch(ie), nbret=nbret)
        select case (nomch(ie))
        case ('DEPL', 'REAC_NODA')
            call getvtx('EFFET', 'NOM_CMP', iocc=ie, scal=nomcmp, nbret=nbret)
            call getvtx('EFFET', 'GROUP_NO', iocc=ie, scal=grp, nbret=nbret)
            call jeexin(jexnom(mesh//'.GROUPENO', grp), iret)
            k = 0
            if (iret .ne. 0) call jelira(jexnom(mesh//'.GROUPENO', grp), 'LONUTI', k)
            if (k .ne. 1) then
                kval = [character(len=24) :: grp, nomeff(ie)]
                call utmess('F', 'LIGNEINFL_10', nk=2, valk=kval)
            end if
            call jeveuo(jexnom(mesh//'.GROUPENO', grp), 'L', vi=gnod)
            ieq = node_eq(gnod(1), nomcmp(1:8))
            if (nomch(ie) .eq. 'DEPL') then
                sol(ieq, ie) = 1.d0
            else
                ieqr(ie) = ieq
                wrk = 0.d0
                wrk(ieq) = 1.d0
                call mrmult('ZERO', lmatr, wrk, sol(1, ie), 1_8, ASTER_TRUE)
                do i = 1, neq
                    if (deeq(2*i) .le. 0) sol(i, ie) = 0.d0
                end do
            end if
        case ('COUPE')
            if (opt .ne. 'RIGI_MECA') call utmess('F', 'LIGNEINFL_24', sk=opt)
            call eff_cut(ie, nomeff(ie), mesh, model, chmat, carael, nume, neq, sol(:, ie))
        case default
            if (opt .ne. 'RIGI_MECA') call utmess('F', 'LIGNEINFL_24', sk=opt)
            call eff_read(ie, mesh, carael, eff(ie))
        end select
    end do
    call eff_efge(neff, eff, nomeff, model, chmat, carael, raide, nume, neq, sol)
!
! - Solutions a = K^-1 g (copy of the matrix, factorized once)
!
    solveu = '&&SURFEF.SOLVEUR'
    call cresol(solveu)
    raidfa = '&&SURFEF.RAIDFA'
    matpre = '&&SURFEF.MATPRE'
    call mtdefs(raidfa, raide, 'V', ' ')
    call mtcopy(raide, raidfa, iret)
    call mtdscr(raidfa)
    call jeveuo(raidfa//'.REFA', 'E', jrefa)
    zk24(jrefa-1+7) = solveu
    call preres(solveu, 'V', iret, matpre, raidfa, nbret, -9999)
    if (iret .eq. 2) call utmess('F', 'ALGELINE4_37', sk=raide)
    vcine = ' '
    call jeexin(raide//'.CCID', iret)
    if (iret .ne. 0) then
        vcine = '&&SURFEF.VCINE'
        call vtcrem(vcine, raide, 'V', 'R')
        call jeveuo(vcine//'.VALE', 'E', vr=vcin)
        vcin = 0.d0
    end if
    call resoud(raidfa, matpre, solveu, vcine, neff, ' ', ' ', ' ', sol, vc, ' ', &
                ASTER_TRUE, 0_8, iret)
    if (vcine .ne. ' ') call detrsd('CHAMP', vcine)
    do ie = 1, neff
        if (ieqr(ie) .ne. 0) sol(ieqr(ie), ie) = sol(ieqr(ie), ie)-1.d0
    end do
!
! - Table
!
    allocate (nompar(neff+5), typpar(neff+5), rv(neff+5))
    nompar(1:5) = [character(len=16) :: 'INST', 'ABSC', 'COOR_X', 'COOR_Y', 'COOR_Z']
    nompar(6:) = nomeff
    typpar = 'R'
    call tbcrsd(resu, 'G')
    call titre()
    call tbajpa(resu, neff+5, nompar, typpar)
    call jeexin(jexnom(mesh//'.GROUPENO', grno), iret)
    if (iret .eq. 0) then
        kval = [character(len=24) :: grno, mesh]
        call utmess('F', 'LIGNEINFL_3', nk=2, valk=kval)
    end if
    call jelira(jexnom(mesh//'.GROUPENO', grno), 'LONUTI', nbno)
    call jeveuo(jexnom(mesh//'.GROUPENO', grno), 'L', vi=gnod)
    rv = 0.d0
    do i = 1, nbno
        ino = gnod(i)
        rv(1) = dble(i)
        if (i .gt. 1) rv(2) = rv(2)+sqrt(sum((coor(3*ino-2:3*ino)-rv(3:5))**2))
        rv(3:5) = coor(3*ino-2:3*ino)
        rv(6:) = 0.d0
        do k = 1, 3
            if (dire(k) .eq. 0.d0) cycle
            ieq = node_eq(ino, cmpd(k))
            rv(6:) = rv(6:)+dire(k)*sol(ieq, :)
        end do
        call tbajli(resu, neff+5, nompar, vi, rv, vc, vk, 0_8)
    end do
    call utmess('I', 'LIGNEINFL_25', ni=2, vali=[neff, nbno], sk=grno)
!
    call detrsd('MATR_ASSE', raidfa)
    deallocate (nomeff, nomch, ieqr, eff, sol, wrk, nompar, typpar, rv)
!
contains
!
    function node_eq(no, cmp) result(iq)
        integer(kind=8), intent(in) :: no
        character(len=8), intent(in) :: cmp
        integer(kind=8) :: iq
        nn = int_to_char8(no)
        call posddl('NUME_DDL', nume, nn, cmp, nun, iq)
        if (iq .eq. 0) then
            kval = [character(len=24) :: nn, cmp]
            call utmess('F', 'LIGNEINFL_6', nk=2, valk=kval)
        end if
    end function node_eq
!
end subroutine surfef
