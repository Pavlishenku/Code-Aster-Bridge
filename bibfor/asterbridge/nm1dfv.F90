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

subroutine nm1dfv(fami, kpg, ksp, imate, materi, option, instam, instap, depsm, sigm, vim, &
                  sigp, vip, dsde)
    use aging_creep_module, only: acr_integ, acr_read, ACR_NMAX
    implicit none
#include "asterfort/rcvalb.h"
#include "asterfort/utmess.h"
    character(len=*), intent(in) :: fami, materi
    integer(kind=8), intent(in) :: kpg, ksp, imate
    character(len=16), intent(in) :: option
    real(kind=8), intent(in) :: instam, instap, depsm, sigm, vim(*)
    real(kind=8), intent(out) :: sigp, vip(*), dsde
! ----------------------------------------------------------------------
!
!     Behaviour BETON_FLUA_VIEIL on one fibre (see aging_creep_module):
!     depsm is the strain increment without the thermal strain; the
!     compliances and the modulus are taken at the middle of the step, the
!     modulus from ELAS when BETON_FLUA_VIEIL has no E. The functions of
!     INST are evaluated at the age of the concrete, INST minus the origin
!     of ages kept in the internal variable INST_ORIG (zero by default, set
!     by the initial state, for instance by CALC_PHASAGE at the birth of a
!     group).
!
! ----------------------------------------------------------------------
    integer(kind=8) :: n, nb, icodre(1)
    real(kind=8) :: tau(ACR_NMAX), jm(ACR_NMAX), jb(ACR_NMAX), taub(ACR_NMAX)
    real(kind=8) :: tm, em, eb, eshm, eshp, esh, valres(1), orig
    logical :: tang
!
    orig = vim(ACR_NMAX+3)
    tm = 0.5d0*(instam+instap)-orig
    call acr_read(fami, kpg, ksp, imate, materi, tm, n, tau, jm, em, esh)
    if (n .eq. 0) call utmess('F', 'FLUVIEIL_1', si=1_8)
    call acr_read(fami, kpg, ksp, imate, materi, instam-orig, nb, taub, jb, eb, eshm)
    call acr_read(fami, kpg, ksp, imate, materi, instap-orig, nb, taub, jb, eb, eshp)
    if (em .le. 0.d0) then
        call rcvalb(fami, kpg, ksp, '+', imate, materi, 'ELAS', 1, 'INST', [tm], 1, ['E'], &
                    valres, icodre, 1)
        em = valres(1)
    end if
    tang = option .eq. 'RIGI_MECA_TANG'
    call acr_integ(n, tau(1:n), jm(1:n), em, instap-instam, depsm-(eshp-eshm), sigm, vim, &
                   sigp, vip, dsde, tang)
    if (.not. tang) then
        vip(ACR_NMAX+2) = eshp
        vip(ACR_NMAX+3) = orig
    end if
!
end subroutine
