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

subroutine op0067()
    use delayed_module, only: dly_concrete, dly_fcm, dly_e, dly_eref, dly_phi, dly_comp, &
                              dly_shrink, dly_relax_ec2, dly_relax_bpel, dly_rbpel, DLY_EC2, &
                              DLY_FIB, DLY_MC90, DLY_BPEL
    implicit none
! ----------------------------------------------------------------------
!
!     OPERATEUR CALC_LOI_DIFFEREE
!
!     Time-dependent properties of a concrete from a design code (see
!     delayed_module): for every loading age t0 of AGE_CHARGEMENT and every
!     age t >= t0 of AGE (or t = t0 + d for every duration d of DUREE), one
!     row with the mean strength and the modulus at t,
!     the creep coefficient phi(t, t0), its reference modulus and the
!     compliance J(t, t0), the autogenous, drying and total shrinkage at t
!     and, with ACIER, the relaxation loss of a tendon tensioned at t0.
!     Input and output in SI units (Pa, 1/Pa), ages in days.
!
! ----------------------------------------------------------------------
#include "asterf_types.h"
#include "asterc/getfac.h"
#include "asterc/getres.h"
#include "asterfort/getvis.h"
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
    character(len=16) :: concep, nomcmd, k16
    character(len=24) :: nompar(11)
    character(len=8) :: typpar(11)
    character(len=24) :: nombp(9)
    type(dly_concrete) :: c
    integer(kind=8) :: nbret, n0, nt, i0, it, nfac, cls, npar, ivbid(1)
    real(kind=8) :: area, perim, t, t0, eca, ecd, sig, fpk, rho, mu0, dsig, v(10), w(9)
    real(kind=8), allocatable :: ages0(:), ages(:)
    complex(kind=8) :: cbid(1)
    character(len=8) :: kbid(1)
    logical :: ok, steel, dur
!
    call infmaj()
    call getres(resu, concep, nomcmd)
    cbid(1) = dcmplx(0.d0, 0.d0)
    ivbid(1) = 0
    kbid(1) = ' '
!
! - Concrete
!
    call getvtx(' ', 'REGLEMENT', scal=k16, nbret=nbret)
    select case (k16)
    case ('EC2')
        c%code = DLY_EC2
    case ('FIB_2010')
        c%code = DLY_FIB
    case ('CEB_MC90_99')
        c%code = DLY_MC90
    case default
        c%code = DLY_BPEL
    end select
    call getvr8(' ', 'F_CK', scal=c%fck, nbret=nbret)
    c%fck = c%fck*1.d-6
    if (c%code .eq. DLY_BPEL .and. c%fck .gt. 60.d0) call utmess('F', 'DIFFERE_3', sr=c%fck)
    call getvr8(' ', 'HUMIDITE', scal=c%rh, nbret=nbret)
    call getvr8(' ', 'AIRE', scal=area, nbret=nbret)
    call getvr8(' ', 'PERIMETRE', scal=perim, nbret=nbret)
    c%h0 = 2.d0*area/perim*1.d3
    c%rm = area/perim*1.d2
    call getvtx(' ', 'CIMENT', scal=k16, nbret=nbret)
    c%cem = 2
    if (nbret .ne. 0) c%cem = index('SNR', k16(1:1))
    c%alpe = 1.d0
    call getvtx(' ', 'GRANULAT', scal=k16, nbret=nbret)
    if (nbret .ne. 0) then
        select case (k16)
        case ('BASALTE')
            c%alpe = 1.2d0
        case ('CALCAIRE')
            c%alpe = 0.9d0
        case ('GRES')
            c%alpe = 0.7d0
        end select
    end if
    c%ts = 0.d0
    call getvr8(' ', 'AGE_SECHAGE', scal=c%ts, nbret=nbret)
    c%rhos = 0.d0
    call getvr8(' ', 'POURC_ARMATURE', scal=c%rhos, nbret=nbret)
!
! - Ages
!
    call getvr8(' ', 'AGE_CHARGEMENT', nbval=0, nbret=n0)
    n0 = -n0
    allocate (ages0(n0))
    call getvr8(' ', 'AGE_CHARGEMENT', nbval=n0, vect=ages0, nbret=nbret)
    call getvr8(' ', 'AGE', nbval=0, nbret=nt)
    dur = nt .eq. 0
    if (dur) then
        call getvr8(' ', 'DUREE', nbval=0, nbret=nt)
        nt = -nt
        allocate (ages(nt))
        call getvr8(' ', 'DUREE', nbval=nt, vect=ages, nbret=nbret)
    else
        nt = -nt
        allocate (ages(nt))
        call getvr8(' ', 'AGE', nbval=nt, vect=ages, nbret=nbret)
    end if
    if (minval(ages0) .le. 0.d0) call utmess('F', 'DIFFERE_1')
    if (.not. dur .and. minval(ages) .le. 0.d0) call utmess('F', 'DIFFERE_1')
!
! - Prestressing steel
!
    call getfac('ACIER', nfac)
    steel = nfac .gt. 0
    if (steel) then
        call getvr8('ACIER', 'SIGMA_INIT', iocc=1, scal=sig, nbret=nbret)
        call getvr8('ACIER', 'F_PK', iocc=1, scal=fpk, nbret=nbret)
        call getvr8('ACIER', 'RHO_1000', iocc=1, scal=rho, nbret=nbret)
        cls = 2
        call getvis('ACIER', 'CLASSE_RELAX', iocc=1, scal=cls, nbret=nbret)
        mu0 = 0.43d0
        call getvtx('ACIER', 'TYPE_RELAX', iocc=1, scal=k16, nbret=nbret)
        if (nbret .ne. 0) then
            if (k16 .eq. 'RN') mu0 = 0.30d0
            if (k16 .eq. 'AUTRE') mu0 = 0.35d0
        end if
    end if
!
! - Table
!
    call tbcrsd(resu, 'G')
    call titre()
    nompar = [character(len=24) :: 'AGE_CHARG', 'AGE', 'F_CM', 'E', 'E_REF', 'PHI', 'J', &
              'EPS_CS', 'EPS_CA', 'EPS_CD', 'DSIG_PR']
    typpar = 'R'
    npar = 10
    if (steel) npar = 11
    call tbajpa(resu, npar, nompar, typpar)
    do i0 = 1, n0
        t0 = ages0(i0)
        do it = 1, nt
            t = ages(it)
            if (dur) t = t0+ages(it)
            if (t .lt. t0) cycle
            call dly_shrink(c, t, eca, ecd, ok)
            if (.not. ok) call utmess('F', 'DIFFERE_2', sr=c%rh)
            v = [t0, t, dly_fcm(c, t)*1.d6, dly_e(c, t)*1.d6, dly_eref(c)*1.d6, &
                 dly_phi(c, t, t0), dly_comp(c, t, t0)*1.d-6, eca+ecd, eca, ecd]
            if (steel) then
                if (c%code .eq. DLY_BPEL) then
                    dsig = dly_relax_bpel(rho, sig/fpk, mu0)*sig*dly_rbpel(c, t-t0)
                else
                    dsig = dly_relax_ec2(cls, rho, sig/fpk, 24.d0*(t-t0))*sig
                end if
            end if
            if (c%code .eq. DLY_BPEL) then
! no split of the shrinkage
                if (steel) then
                    nombp(1:8) = nompar(1:8)
                    nombp(9) = nompar(11)
                    w(1:8) = v(1:8)
                    w(9) = dsig
                    call tbajli(resu, 9_8, nombp, ivbid, w, cbid, kbid, 0_8)
                else
                    call tbajli(resu, 8_8, nompar(1:8), ivbid, v(1:8), cbid, kbid, 0_8)
                end if
            else if (steel) then
                call tbajli(resu, 11_8, nompar, ivbid, [v, dsig], cbid, kbid, 0_8)
            else
                call tbajli(resu, 10_8, nompar(1:10), ivbid, v, cbid, kbid, 0_8)
            end if
        end do
    end do
    deallocate (ages0, ages)
!
end subroutine
