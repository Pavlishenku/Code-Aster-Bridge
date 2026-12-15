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

subroutine op0064()
    use flutter_module, only: flt_data, flt_branches
    implicit none
! ----------------------------------------------------------------------
!
!     OPERATEUR CALC_FLOTTEMENT
!
!     Multimode flutter of a bridge deck (see flutter_module) on the modes of
!     MODE_MECA: strips at the midpoints of the segment cells of GROUP_MA, wind
!     along the horizontal DIRECTION, global Z up. The speeds of the sweep
!     VITESSE_MIN to VITESSE_MAX give the branches (rows BRANCHE: speed, mode,
!     frequency, damping ratio); the first speed where the least damping ratio
!     vanishes, refined by bisection, is the critical speed (row CRITIQUE).
!
! ----------------------------------------------------------------------
#include "jeveux.h"
#include "asterc/getres.h"
#include "asterfort/cnocns.h"
#include "asterfort/detrsd.h"
#include "asterfort/dismoi.h"
#include "asterfort/getelem.h"
#include "asterfort/getvid.h"
#include "asterfort/getvis.h"
#include "asterfort/getvr8.h"
#include "asterfort/getvtx.h"
#include "asterfort/infmaj.h"
#include "asterfort/int_to_char8.h"
#include "asterfort/jedetr.h"
#include "asterfort/jeveuo.h"
#include "asterfort/jexnum.h"
#include "asterfort/rsadpa.h"
#include "asterfort/rsexch.h"
#include "asterfort/rsorac.h"
#include "asterfort/tbajli.h"
#include "asterfort/tbajpa.h"
#include "asterfort/tbcrsd.h"
#include "asterfort/tbexip.h"
#include "asterfort/tbexve.h"
#include "asterfort/titre.h"
#include "asterfort/utmess.h"
!
    character(len=8), parameter :: cmpn(6) = ['DX      ', 'DY      ', 'DZ      ', &
                                              'DRX     ', 'DRY     ', 'DRZ     ']
    character(len=8), parameter :: dern(9) = ['K       ', 'H1      ', 'H2      ', 'H3      ', &
                                              'H4      ', 'A1      ', 'A2      ', 'A3      ', &
                                              'A4      ']
    character(len=8) :: resu, mode, mesh, k8b, tabd
    character(len=16) :: concep, nomcmd, k16
    character(len=19) :: cham, cns
    character(len=24), parameter :: lcell = '&&OP0064.CELLS', tmp = '&&OP0064.COL'
    character(len=24) :: nompar(6), ktyp
    character(len=8) :: typpar(6)
    integer(kind=8) :: nbret, nbord, nm, im, iord, ncell, ic, k, j, in, nn, ncmp, icm, ijv
    integer(kind=8) :: nsw, isw, it, jmin, nrow
    integer(kind=8) :: tord(1)
    integer(kind=8), allocatable :: ordr(:)
    integer(kind=8), pointer :: cells(:) => null(), cnx(:) => null(), cnsd(:) => null()
    real(kind=8), pointer :: coor(:) => null(), cnsv(:) => null(), rv(:) => null()
    character(len=8), pointer :: cnsc(:) => null()
    aster_logical, pointer :: cnsl(:) => null()
    aster_logical :: exist
    real(kind=8) :: dir(2), d(3), a(3), dx(3), v1(6), mg, rbid, umin, umax, u, ulo, uhi, zlo
    real(kind=8) :: zmin, ommin, bw
    real(kind=8), allocatable :: amor(:), nodv(:, :, :), freq(:), omb(:), zb(:)
    type(flt_data) :: f
    logical :: ok
    integer(kind=8) :: vibid(1)
    complex(kind=8) :: cbid(1)
!
    call infmaj()
    call getres(resu, concep, nomcmd)
    rbid = 0.d0
    cbid(1) = dcmplx(0.d0, 0.d0)
    k8b = ' '
!
! - Wind, aerodynamics
!
    dir = [1.d0, 0.d0]
    call getvr8(' ', 'DIRECTION', nbval=2, vect=dir, nbret=nbret)
    if (hypot(dir(1), dir(2)) .le. 0.d0) call utmess('F', 'RAFALE_1')
    d = [dir(1), dir(2), 0.d0]/hypot(dir(1), dir(2))
    a = [-d(2), d(1), 0.d0]
    call getvr8(' ', 'RHO', scal=f%rho, nbret=nbret)
    call getvr8(' ', 'LARGEUR', scal=f%b, nbret=nbret)
    bw = f%b
    call getvtx(' ', 'MODELE_AERO', scal=k16, nbret=nbret)
    if (k16 .eq. 'THEODORSEN') then
        f%kind = 1
        f%b = 0.5d0*f%b
        call getvr8(' ', 'POSITION_AXE', scal=f%a, nbret=nbret)
    else
        f%kind = 2
        call getvid(' ', 'TABLE_DERIVEES', scal=tabd, nbret=nbret)
        do k = 1, 9
            call tbexip(tabd, dern(k), exist, ktyp)
            if (.not. exist) call utmess('F', 'FLOTTEMENT_1', nk=2, valk=[dern(k), tabd])
            call tbexve(tabd, dern(k), tmp, 'V', nrow, ktyp)
            call jeveuo(tmp, 'L', vr=rv)
            if (k .eq. 1) allocate (f%der(9, nrow))
            f%der(k, :) = rv(1:nrow)
            call jedetr(tmp)
        end do
        do j = 2, nrow
            if (f%der(1, j) .le. f%der(1, j-1)) call utmess('F', 'FLOTTEMENT_2', sk=tabd)
        end do
    end if
    call getvr8(' ', 'VITESSE_MIN', scal=umin, nbret=nbret)
    call getvr8(' ', 'VITESSE_MAX', scal=umax, nbret=nbret)
    call getvis(' ', 'NB_VITESSE', scal=nsw, nbret=nbret)
    if (umin .le. 0.d0 .or. umax .le. umin) call utmess('F', 'FLOTTEMENT_3')
!
! - Modes
!
    call getvid(' ', 'MODE_MECA', scal=mode, nbret=nbret)
    call rsorac(mode, 'LONUTI', 0_8, rbid, k8b, cbid(1), rbid, k8b, tord, 1_8, nbret)
    nbord = tord(1)
    allocate (ordr(max(nbord, 1)))
    call rsorac(mode, 'TOUT_ORDRE', 0_8, rbid, k8b, cbid(1), rbid, k8b, ordr, nbord, nbret)
    call getvis(' ', 'NUME_ORDRE', nbval=0, nbret=nm)
    if (nm .ne. 0) then
        nm = -nm
        deallocate (ordr)
        allocate (ordr(nm))
        call getvis(' ', 'NUME_ORDRE', nbval=nm, vect=ordr, nbret=nbret)
    else
        nm = nbord
    end if
    if (nm .eq. 0) call utmess('F', 'RAFALE_2', sk=mode)
    call getvr8(' ', 'AMOR_REDUIT', nbval=0, nbret=nn)
    nn = -nn
    allocate (amor(nn))
    call getvr8(' ', 'AMOR_REDUIT', nbval=nn, vect=amor, nbret=nbret)
    if (nn .ne. 1 .and. nn .ne. nm) call utmess('F', 'RAFALE_3', ni=2, vali=[nn, nm])
    allocate (f%om(nm), f%zeta(nm), freq(nm), omb(nm), zb(nm))
!
    call rsexch('F', mode, 'DEPL', ordr(1), cham, nbret)
    call dismoi('NOM_MAILLA', cham, 'CHAMP', repk=mesh)
    call jeveuo(mesh//'.COORDO    .VALE', 'L', vr=coor)
    call getelem(mesh, ' ', 1_8, 'F', lcell, ncell)
    call jeveuo(lcell, 'L', vi=cells)
    call dismoi('NB_NO_MAILLA', mesh, 'MAILLAGE', repi=nn)
    allocate (nodv(6, nn, nm))
    nodv = 0.d0
    cns = '&&OP0064.CNS'
    do im = 1, nm
        iord = ordr(im)
        call rsadpa(mode, 'L', 1_8, 'FREQ', iord, 0_8, sjv=ijv)
        freq(im) = zr(ijv)
        call rsadpa(mode, 'L', 1_8, 'MASS_GENE', iord, 0_8, sjv=ijv)
        mg = zr(ijv)
        if (freq(im) .le. 0.d0 .or. mg .le. 0.d0) call utmess('F', 'RAFALE_4', si=iord)
        f%om(im) = 2.d0*acos(-1.d0)*freq(im)
        f%zeta(im) = amor(min(im, size(amor)))
        call rsexch('F', mode, 'DEPL', iord, cham, nbret)
        call cnocns(cham, 'V', cns)
        call jeveuo(cns//'.CNSD', 'L', vi=cnsd)
        call jeveuo(cns//'.CNSC', 'L', vk8=cnsc)
        call jeveuo(cns//'.CNSV', 'L', vr=cnsv)
        call jeveuo(cns//'.CNSL', 'L', vl=cnsl)
        ncmp = cnsd(2)
        do k = 1, 6
            icm = findloc(cnsc(1:ncmp), cmpn(k), 1)
            if (icm .eq. 0) cycle
            do in = 1, nn
                j = (in-1)*ncmp+icm
                if (cnsl(j)) nodv(k, in, im) = cnsv(j)/sqrt(mg)
            end do
        end do
        call detrsd('CHAM_NO_S', cns)
    end do
!
! - Strips: (h downwards, alpha nose-up) per mode
!
    allocate (f%len(ncell), f%t(2, nm, ncell))
    do ic = 1, ncell
        call jeveuo(jexnum(mesh//'.CONNEX', cells(ic)), 'L', vi=cnx)
        if (size(cnx) .lt. 2) call utmess('F', 'RAFALE_5', sk=int_to_char8(cells(ic)))
        do k = 1, 3
            dx(k) = coor(3*(cnx(2)-1)+k)-coor(3*(cnx(1)-1)+k)
        end do
        f%len(ic) = norm2(dx)
        do im = 1, nm
            v1 = 0.5d0*(nodv(:, cnx(1), im)+nodv(:, cnx(2), im))
            f%t(1, im, ic) = -v1(3)
            f%t(2, im, ic) = dot_product(v1(4:6), a)
        end do
    end do
    call jedetr(lcell)
!
! - Sweep, then bisection on the least damping ratio
!
    call tbcrsd(resu, 'G')
    call titre()
    nompar = [character(len=24) :: 'TYPE', 'VITESSE', 'NUME_ORDRE', 'FREQ', 'AMOR_REDUIT', &
              'K_RED']
    typpar = [character(len=8) :: 'K8', 'R', 'I', 'R', 'R', 'R']
    call tbajpa(resu, 6_8, nompar, typpar)
    zlo = 0.d0
    ulo = umin
    do isw = 0, nsw
        u = umin+(umax-umin)*dble(isw)/dble(nsw)
        call flt_branches(f, u, omb, zb, ok)
        if (.not. ok) call utmess('F', 'FLOTTEMENT_4', sr=u)
        do im = 1, nm
            call tbajli(resu, 6_8, nompar, [ordr(im)], &
                        [u, omb(im)/(2.d0*acos(-1.d0)), zb(im), bw*omb(im)/u], cbid, &
                        ['BRANCHE'], 0_8)
        end do
        zmin = minval(zb)
        if (isw .gt. 0 .and. zlo .ge. 0.d0 .and. zmin .lt. 0.d0) then
            uhi = u
            do it = 1, 60
                u = 0.5d0*(ulo+uhi)
                call flt_branches(f, u, omb, zb, ok)
                if (.not. ok) call utmess('F', 'FLOTTEMENT_4', sr=u)
                if (minval(zb) .ge. 0.d0) then
                    ulo = u
                else
                    uhi = u
                end if
            end do
            u = 0.5d0*(ulo+uhi)
            call flt_branches(f, u, omb, zb, ok)
            jmin = minloc(zb, 1)
            ommin = omb(jmin)
            call tbajli(resu, 6_8, nompar, [ordr(jmin)], &
                        [u, ommin/(2.d0*acos(-1.d0)), zb(jmin), bw*ommin/u], cbid, &
                        ['CRITIQUE'], 0_8)
            exit
        end if
        if (isw .eq. 0 .and. zmin .lt. 0.d0) call utmess('A', 'FLOTTEMENT_5', sr=u)
        zlo = zmin
        ulo = u
        if (isw .eq. nsw) call utmess('A', 'FLOTTEMENT_6', sr=umax)
    end do
!
end subroutine
