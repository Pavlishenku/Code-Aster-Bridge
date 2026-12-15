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

subroutine op0087()
!
    implicit none
!
#include "asterf_types.h"
#include "jeveux.h"
#include "asterc/getfac.h"
#include "asterc/getres.h"
#include "asterfort/getvid.h"
#include "asterfort/getvr8.h"
#include "asterfort/getvtx.h"
#include "asterfort/infmaj.h"
#include "asterfort/jedema.h"
#include "asterfort/jelira.h"
#include "asterfort/jemarq.h"
#include "asterfort/jeveuo.h"
#include "asterfort/jexnom.h"
#include "asterfort/jexnum.h"
#include "asterfort/tbajli.h"
#include "asterfort/tbajpa.h"
#include "asterfort/tbcrsd.h"
#include "asterfort/utmess.h"
! ----------------------------------------------------------------------
!
!     CALC_PRETENSION
!
!     Tension of a pretensioned strand just after release, before the
!     elastic shortening of the member, at the nodes of its mesh: the
!     force P0 is transferred to the concrete by bond over the
!     transmission length lpt, from the end of the debonded (sheathed)
!     length lg1, lg2 at each end:
!       N(s) = P0 min(g(s - lg1), g(L - lg2 - s)),
!       g(u) = 0 for u <= 0, f(u/lpt) for 0 < u < lpt, 1 beyond,
!     f(v) = v (linear law, EN 1992-1-1 8.10.2.2 (2)) or 2 v - v**2
!     (parabolic law). lpt is given, or computed by EN 1992-1-1 8.10.2.2:
!       lpt = alpha1 alpha2 phi sigma_pm0/fbpt, fbpt = eta_p1 eta_1 fctd,
!     sigma_pm0 = P0/Ap, multiplied by 0.8 or 1.2 for the design values
!     lpt1, lpt2 (8.10.2.2 (3)).
!
!     The nodes are ordered from the anchor GROUP_NO_ANCRAGE(1) along the
!     chain of SEG2 cells, with the abscissa of DEFI_CABLE_BP (sum of
!     the chords): the table (ABSC_CURV, N) is the tension given to
!     DEFI_CABLE_BP by MODI_CABLE_RUPT. The release itself is then the
!     equilibrium of the bonded strand with its initial stress
!     (AFFE_CHAR_MECA, RELA_CINE_BP with SIGM_BPEL = 'OUI').
!
! ----------------------------------------------------------------------
    character(len=8) :: resu, mesh
    character(len=16) :: concep, k16bid, loi, valeur, typarm, relach, adher
    character(len=24) :: grma, granc(2)
    character(len=8) :: vk(1)
    character(len=24) :: nompar(3)
    character(len=8) :: typpar(3)
    complex(kind=8) :: vc(1)
    integer(kind=8) :: nbret, nbma, nb, i, k, nanc(2), cur, nfac, iused
    integer(kind=8), pointer :: lma(:) => null(), cnx(:) => null(), gno(:) => null()
    integer(kind=8), allocatable :: ord(:)
    aster_logical, allocatable :: used(:)
    aster_logical :: found
    real(kind=8) :: p0, lg(2), lpt, coef, ltot, phi, ap, fctd, a1, a2, etap1, eta1
    real(kind=8), allocatable :: absc(:), ten(:)
    real(kind=8), pointer :: coor(:) => null()
!
    data nompar/'NUME_NOEUD', 'ABSC_CURV', 'N'/
    data typpar/'I', 'R', 'R'/
!
    call jemarq()
    call infmaj()
    call getres(resu, concep, k16bid)
    call getvid(' ', 'MAILLAGE', scal=mesh, nbret=nbret)
    call getvtx(' ', 'GROUP_MA', scal=grma, nbret=nbret)
    call getvtx(' ', 'GROUP_NO_ANCRAGE', nbval=2, vect=granc, nbret=nbret)
    call getvr8(' ', 'TENSION', scal=p0, nbret=nbret)
    lg(:) = 0.d0
    call getvr8(' ', 'LONG_GAINE', nbval=2, vect=lg, nbret=nbret)
    call getvtx(' ', 'LOI', scal=loi, nbret=nbret)
    call getvtx(' ', 'VALEUR', scal=valeur, nbret=nbret)
!
! - Transmission length
!
    call getvr8(' ', 'LONG_TRANSMISSION', scal=lpt, nbret=nbret)
    call getfac('EC2', nfac)
    if (nfac .eq. 1) then
        call getvr8('EC2', 'DIAMETRE', iocc=1, scal=phi, nbret=nbret)
        call getvr8('EC2', 'SECTION', iocc=1, scal=ap, nbret=nbret)
        call getvr8('EC2', 'FCTD', iocc=1, scal=fctd, nbret=nbret)
        call getvtx('EC2', 'TYPE_ARMATURE', iocc=1, scal=typarm, nbret=nbret)
        call getvtx('EC2', 'RELACHEMENT', iocc=1, scal=relach, nbret=nbret)
        call getvtx('EC2', 'ADHERENCE', iocc=1, scal=adher, nbret=nbret)
        a1 = 1.d0
        if (relach .eq. 'BRUSQUE') a1 = 1.25d0
        if (typarm .eq. 'TORON') then
            a2 = 0.19d0
            etap1 = 3.2d0
        else
            a2 = 0.25d0
            etap1 = 2.7d0
        end if
        eta1 = 1.d0
        if (adher .eq. 'MEDIOCRE') eta1 = 0.7d0
        lpt = a1*a2*phi*(p0/ap)/(etap1*eta1*fctd)
    end if
    coef = 1.d0
    if (valeur .eq. 'INFERIEURE') coef = 0.8d0
    if (valeur .eq. 'SUPERIEURE') coef = 1.2d0
    lpt = coef*lpt
    call utmess('I', 'PRECONT_11', sr=lpt)
!
! - Nodes of the strand, ordered from anchor 1 along the chain of cells
!
    do k = 1, 2
        call jelira(jexnom(mesh//'.GROUPENO', granc(k)), 'LONUTI', nb)
        if (nb .ne. 1) call utmess('F', 'PRECONT_9', sk=granc(k))
        call jeveuo(jexnom(mesh//'.GROUPENO', granc(k)), 'L', vi=gno)
        nanc(k) = gno(1)
    end do
    call jelira(jexnom(mesh//'.GROUPEMA', grma), 'LONUTI', nbma)
    call jeveuo(jexnom(mesh//'.GROUPEMA', grma), 'L', vi=lma)
    call jeveuo(mesh//'.COORDO    .VALE', 'L', vr=coor)
    allocate (ord(nbma+1), used(nbma), absc(nbma+1), ten(nbma+1))
    used(:) = .false.
    cur = nanc(1)
    ord(1) = cur
    absc(1) = 0.d0
    do i = 1, nbma
        found = .false.
        do k = 1, nbma
            if (used(k)) cycle
            call jelira(jexnum(mesh//'.CONNEX', lma(k)), 'LONMAX', nb)
            if (nb .ne. 2) call utmess('F', 'PRECONT_10', sk=grma)
            call jeveuo(jexnum(mesh//'.CONNEX', lma(k)), 'L', vi=cnx)
            if (cnx(1) .eq. cur) then
                cur = cnx(2)
            else if (cnx(2) .eq. cur) then
                cur = cnx(1)
            else
                cycle
            end if
            used(k) = .true.
            found = .true.
            iused = k
            exit
        end do
        if (.not. found) call utmess('F', 'PRECONT_10', sk=grma)
        ord(i+1) = cur
        absc(i+1) = absc(i)+norm2(coor(3*cur-2:3*cur)-coor(3*ord(i)-2:3*ord(i)))
    end do
    if (cur .ne. nanc(2)) call utmess('F', 'PRECONT_10', sk=grma)
    ltot = absc(nbma+1)
    if (lg(1)+lg(2) .ge. ltot) call utmess('F', 'PRECONT_12', nr=3, &
                                           valr=(/lg(1), lg(2), ltot/))
!
! - Tension
!
    do i = 1, nbma+1
        ten(i) = p0*min(bond(absc(i)-lg(1)), bond(ltot-lg(2)-absc(i)))
    end do
!
! - Table
!
    call tbcrsd(resu, 'G')
    call tbajpa(resu, 3_8, nompar, typpar)
    vk(1) = ' '
    vc(1) = (0.d0, 0.d0)
    do i = 1, nbma+1
        call tbajli(resu, 3_8, nompar, [ord(i)], [absc(i), ten(i)], vc, vk, 0_8)
    end do
!
    deallocate (ord, used, absc, ten)
    call jedema()
!
contains
!
    function bond(u) result(g)
        real(kind=8), intent(in) :: u
        real(kind=8) :: g, v
        if (u .le. 0.d0) then
            g = 0.d0
        else if (u .ge. lpt) then
            g = 1.d0
        else
            v = u/lpt
            if (loi .eq. 'PARABOLIQUE') then
                g = 2.d0*v-v*v
            else
                g = v
            end if
        end if
    end function bond
!
end subroutine
