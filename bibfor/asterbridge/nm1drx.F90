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

subroutine nm1drx(fami, kpg, ksp, imate, instam, instap, depsm, sigm, vim, sigp, vip, dsde)
    use delayed_module, only: dly_relax_ec2
    implicit none
#include "asterfort/rcvalb.h"
#include "asterfort/utmess.h"
    character(len=*), intent(in) :: fami
    integer(kind=8), intent(in) :: kpg, ksp, imate
    real(kind=8), intent(in) :: instam, instap, depsm, sigm, vim(*)
    real(kind=8), intent(out) :: sigp, vip(*), dsde
! ----------------------------------------------------------------------
!
!     RELAX_EC2: 1D relaxation of a prestressing steel, EN 1992-1-1
!     3.3.2 (7) (expressions 3.28 to 3.30, classes 1 to 3) under a
!     variable strain by the equivalent time method of annex D.
!
!     The loss at the time t (hours) of a steel set at the stress s0 is
!       L(t, s0) = k rho_1000 exp(a mu) (t / 1000)**(0.75 (1 - mu)) 1e-5 s0
!     with mu = s0 / fpk and (k, a) = (5.39, 6.7), (0.66, 9.1), (1.98, 8)
!     for the classes 1, 2, 3. Over a step, the strain increment is taken
!     at its start (annex D: instantaneous deformation at t_i): with the
!     trial stress sig_tr = sigm + E depsm and the relaxation lost so far
!     cum (V1), the initial stress of the stage is s0 = sig_tr + cum, the
!     equivalent time t_e solves L(t_e, s0) = cum, and
!       dsig_pr = L(t_e + dt, s0) - cum,   sigp = sig_tr - dsig_pr.
!     dt = (instap - instam) COEF_TEMPS (hours per unit of INST). No
!     relaxation in compression. V2 is t_e + dt.
!
!     The tangent is E (1 - d dsig_pr / d s0), the derivative by central
!     differences.
!
! ----------------------------------------------------------------------
    integer(kind=8) :: icodre(4), ncls
    real(kind=8) :: valres(4), e, rho, fpk, ctime, dt, cum, sigtr, dpr, h, te
    character(len=16), parameter :: nomres(4) = (/'CLASSE    ', 'RHO_1000  ', &
                                                  'F_PRG     ', 'COEF_TEMPS'/)
!
    call rcvalb(fami, kpg, ksp, '+', imate, ' ', 'ELAS', 0, ' ', [0.d0], 1, ['E'], &
                valres, icodre, 1)
    e = valres(1)
    call rcvalb(fami, kpg, ksp, '+', imate, ' ', 'RELAX_EC2', 0, ' ', [0.d0], 4, nomres, &
                valres, icodre, 1)
    ncls = nint(valres(1))
    rho = valres(2)
    fpk = valres(3)
    ctime = valres(4)
    if (ncls .lt. 1 .or. ncls .gt. 3 .or. fpk .le. 0.d0) call utmess('F', 'RELAXEC2_2')
!
    dt = max(instap-instam, 0.d0)*ctime
    cum = vim(1)
    sigtr = sigm+e*depsm
    call stage_loss(sigtr+cum, dpr, te)
    sigp = sigtr-dpr
    vip(1) = cum+dpr
    vip(2) = te+dt
!
    dsde = e
    if (dpr .gt. 0.d0) then
        h = 1.d-6*(sigtr+cum)
        call stage_loss(sigtr+cum+h, valres(1), te)
        call stage_loss(sigtr+cum-h, valres(2), te)
        dsde = e*(1.d0-(valres(1)-valres(2))/(2.d0*h))
    end if
!
contains
!
! loss of the stage of initial stress s0, equivalent time of cum
    subroutine stage_loss(s0, loss, teq)
        real(kind=8), intent(in) :: s0
        real(kind=8), intent(out) :: loss, teq
        real(kind=8) :: mu, p, lref
        loss = 0.d0
        teq = 0.d0
        if (s0 .le. 0.d0) return
        mu = min(s0/fpk, 1.d0)
        p = 0.75d0*(1.d0-mu)
        lref = dly_relax_ec2(ncls, rho, mu, 1000.d0)*s0
        if (lref .le. 0.d0) return
        if (cum .gt. 0.d0) then
            if (p .le. 1.d-12) then
! no growth with time at mu = 1: the loss stays at its 1000 h value
                loss = max(lref-cum, 0.d0)
                return
            end if
            teq = 1000.d0*(cum/lref)**(1.d0/p)
        end if
        if (dt .gt. 0.d0) loss = max(dly_relax_ec2(ncls, rho, mu, teq+dt)*s0-cum, 0.d0)
    end subroutine stage_loss
!
end subroutine nm1drx
