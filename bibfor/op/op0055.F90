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

subroutine op0055()
    use wind_module, only: wnd_terrain, wnd_region, wnd_cprob, wnd_ki, wnd_profile, &
                           wnd_cfx0, wnd_cfx
    implicit none
! ----------------------------------------------------------------------
!
!     OPERATEUR CALC_VENT
!
!     Static wind of EN 1991-1-4 (and of its French national annex) on
!     bridges: basic velocity, mean wind, turbulence intensity and peak
!     velocity pressure at the heights of HAUTEUR (rows PROFIL), and for each
!     occurrence of TABLIER (rows TABLIER) the forces per unit length of deck
!     at its reference height ze (8.3):
!       F_X = cscd cfx qp(ze) H_REF   transverse, in the wind direction,
!       F_Z = cfz qp(ze) b            vertical, to be taken upwards and
!                                     downwards (8.3.3),
!       M_X = F_Z b / 4               torsion of F_Z at the eccentricity b/4,
!       F_Y = C_LONG F_X              longitudinal (8.3.4: 25 % for plated
!                                     bridges, 50 % for truss bridges).
!
! ----------------------------------------------------------------------
#include "jeveux.h"
#include "asterc/getfac.h"
#include "asterc/getres.h"
#include "asterfort/getvr8.h"
#include "asterfort/getvtx.h"
#include "asterfort/infmaj.h"
#include "asterfort/tbajli.h"
#include "asterfort/tbajpa.h"
#include "asterfort/tbcrsd.h"
#include "asterfort/titre.h"
#include "asterfort/utmess.h"
!
    character(len=8) :: resu
    character(len=16) :: concep, nomcmd, annex, cat, region, oro, curve
    character(len=24) :: cas, vkd(2)
    character(len=24) :: nompar(19)
    character(len=8) :: typpar(19)
    integer(kind=8) :: nbret, nz, iz, nocc, iocc
    real(kind=8) :: vb0, vb, cdir, cseas, cprob, t, z0, zmin, co, ki, rho, qb
    real(kind=8) :: z, cr, vm, iv, qp, b, dtot, href, slope, incl, cscd, cfz, clong
    real(kind=8) :: bd, cfx0, cfx, fx
    real(kind=8), allocatable :: zz(:)
    logical :: ok, complex
    integer(kind=8) :: vibid(1)
    complex(kind=8) :: cbid(1)
!
    call infmaj()
    call getres(resu, concep, nomcmd)
!
! - Site
!
    call getvtx(' ', 'ANNEXE', scal=annex, nbret=nbret)
    call getvr8(' ', 'VB_0', scal=vb0, nbret=nbret)
    if (nbret .eq. 0) then
        call getvtx(' ', 'REGION', scal=region, nbret=nbret)
        if (annex .ne. 'FR') call utmess('F', 'VENT_1', sk=region)
        call wnd_region(region, vb0, ok)
        if (.not. ok) call utmess('F', 'VENT_1', sk=region)
    end if
    call getvr8(' ', 'C_DIR', scal=cdir, nbret=nbret)
    call getvr8(' ', 'C_SEASON', scal=cseas, nbret=nbret)
    cprob = 1.d0
    call getvr8(' ', 'C_PROB', scal=cprob, nbret=nbret)
    call getvr8(' ', 'PERIODE_RETOUR', scal=t, nbret=nbret)
    if (nbret .ne. 0) then
        if (t .le. 1.d0) call utmess('F', 'VENT_2', sr=t)
        cprob = wnd_cprob(annex, t)
    end if
    vb = cdir*cseas*cprob*vb0
!
    call getvtx(' ', 'CATEGORIE_TERRAIN', scal=cat, nbret=nbret)
    if (nbret .ne. 0) then
        call wnd_terrain(annex, cat, z0, zmin, ok)
        if (.not. ok) call utmess('F', 'VENT_3', nk=2, valk=[cat, annex])
    else
        call getvr8(' ', 'Z0', scal=z0, nbret=nbret)
        call getvr8(' ', 'Z_MIN', scal=zmin, nbret=nbret)
    end if
    call getvr8(' ', 'C_O', scal=co, nbret=nbret)
    call getvtx(' ', 'OROGRAPHIE', scal=oro, nbret=nbret)
    complex = oro .eq. 'COMPLEXE'
    ki = wnd_ki(annex, z0)
    call getvr8(' ', 'K_I', scal=ki, nbret=nbret)
    rho = 1.25d0
    if (annex .eq. 'FR') rho = 1.225d0
    call getvr8(' ', 'RHO', scal=rho, nbret=nbret)
    qb = 0.5d0*rho*vb*vb
!
! - Table
!
    call tbcrsd(resu, 'G')
    call titre()
    nompar = [character(len=24) :: 'TYPE', 'NOM_CAS', 'Z', 'V_B', 'Q_B', 'C_R', 'V_M', &
              'I_V', 'Q_P', 'C_E', 'B_SUR_D', 'C_FX0', 'C_FX', 'F_X', 'F_Y', 'F_Z', 'M_X', &
              'Z_0', 'K_I']
    typpar = [character(len=8) :: 'K8', 'K24', 'R', 'R', 'R', 'R', 'R', 'R', 'R', 'R', &
              'R', 'R', 'R', 'R', 'R', 'R', 'R', 'R', 'R']
    call tbajpa(resu, 19_8, nompar, typpar)
!
! - Profile
!
    call getvr8(' ', 'HAUTEUR', nbval=0, nbret=nz)
    nz = -nz
    if (nz .gt. 0) then
        allocate (zz(nz))
        call getvr8(' ', 'HAUTEUR', nbval=nz, vect=zz, nbret=nbret)
        do iz = 1, nz
            z = zz(iz)
            call check_height(z)
            call wnd_profile(z, vb, z0, zmin, co, ki, rho, complex, cr, vm, iv, qp)
            call tbajli(resu, 11_8, [nompar(1), nompar(3:10), nompar(18:19)], vibid, &
                        [z, vb, qb, cr, vm, iv, qp, qp/qb, z0, ki], cbid, ['PROFIL'], 0_8)
        end do
        deallocate (zz)
    end if
!
! - Decks
!
    call getfac('TABLIER', nocc)
    do iocc = 1, nocc
        call getvtx('TABLIER', 'NOM_CAS', iocc=iocc, scal=cas, nbret=nbret)
        call getvr8('TABLIER', 'Z_E', iocc=iocc, scal=z, nbret=nbret)
        call getvr8('TABLIER', 'LARGEUR', iocc=iocc, scal=b, nbret=nbret)
        call getvr8('TABLIER', 'D_TOT', iocc=iocc, scal=dtot, nbret=nbret)
        href = dtot
        call getvr8('TABLIER', 'H_REF', iocc=iocc, scal=href, nbret=nbret)
        call getvtx('TABLIER', 'COURBE', iocc=iocc, scal=curve, nbret=nbret)
        call getvr8('TABLIER', 'PENTE', iocc=iocc, scal=slope, nbret=nbret)
        call getvr8('TABLIER', 'ANGL_INCL', iocc=iocc, scal=incl, nbret=nbret)
        call getvr8('TABLIER', 'C_SCD', iocc=iocc, scal=cscd, nbret=nbret)
        call getvr8('TABLIER', 'C_FZ', iocc=iocc, scal=cfz, nbret=nbret)
        call getvr8('TABLIER', 'C_LONG', iocc=iocc, scal=clong, nbret=nbret)
        call check_height(z)
        call wnd_profile(z, vb, z0, zmin, co, ki, rho, complex, cr, vm, iv, qp)
        bd = b/dtot
        if (bd .gt. 12.d0) call utmess('A', 'VENT_5', sk=cas, sr=bd)
        cfx0 = wnd_cfx0(bd, curve .eq. 'B')
        call getvr8('TABLIER', 'C_FX0', iocc=iocc, scal=cfx0, nbret=nbret)
        cfx = wnd_cfx(cfx0, slope, incl)
        fx = cscd*cfx*qp*href
        vkd = [character(len=24) :: 'TABLIER', cas]
        call tbajli(resu, 19_8, nompar, vibid, &
                    [z, vb, qb, cr, vm, iv, qp, qp/qb, bd, cfx0, cfx, fx, clong*fx, &
                     cfz*qp*b, cfz*qp*b*b/4.d0, z0, ki], cbid, vkd, 0_8)
    end do
!
contains
!
    subroutine check_height(zc)
        real(kind=8), intent(in) :: zc
        if (zc .le. 0.d0) call utmess('F', 'VENT_4', sr=zc)
        if (zc .gt. 200.d0) call utmess('A', 'VENT_6', sr=zc)
    end subroutine check_height
!
end subroutine
