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

module aging_creep_module
! ----------------------------------------------------------------------
!
!     Uniaxial linear aging creep, behaviour BETON_FLUA_VIEIL.
!
!     Strain history (principle of superposition, rate form):
!
!       eps(t) - eps_sh(t) - eps_th(t) = int dsigma(t')/E(t')
!                 + sum_i int J_i(t') (1 - exp(-(t - t')/tau_i)) dsigma(t')
!
!     the J_i(t') being aging compliances of Kelvin units of retardation
!     time tau_i, E(t') the aging modulus and eps_sh an imposed shrinkage.
!     A product compliance A(t0) sum a_i (...) of CALC_CHAINE_KELVIN is the
!     case J_i(t) = A(t) a_i.
!
!     Internal variable of unit i: u_i = int J_i(t') exp(-(t - t')/tau_i)
!     dsigma(t'); the creep strain is sum_i (S_i - u_i), S_i = int J_i dsigma.
!     Over a step of length dt, sigma linear in time, J_i and E taken at the
!     middle of the step (exact for constant J_i and E):
!
!       beta_i = exp(-dt/tau_i), lambda_i = tau_i/dt (1 - beta_i),
!       u_i+ = beta_i u_i- + J_i lambda_i dsigma,
!       deps_cr = sum_i [J_i (1 - lambda_i) dsigma + (1 - beta_i) u_i-],
!       dsigma = (deps - deps_sh - sum (1 - beta_i) u_i-)
!                / (1/E + sum J_i (1 - lambda_i)),
!
!     the denominator being the inverse of the tangent modulus (exponential
!     algorithm of Bazant, 1971; linear, no local iteration).
!
!     Internal variables: u_1 .. u_NMAX, creep strain, shrinkage strain.
!
! ----------------------------------------------------------------------
    implicit none
    private
    public :: acr_integ, acr_read, ACR_NMAX
!
    integer(kind=8), parameter :: ACR_NMAX = 16
!
contains
!
! - Material at time t: number of units n, tau, J(t), E(t) (0 if absent,
!   then taken from ELAS by the caller) and shrinkage eps_sh(t)
!
    subroutine acr_read(fami, kpg, ksp, imate, materi, t, n, tau, jt, et, esh)
#include "asterfort/rcvalb.h"
#include "asterfort/utmess.h"
        character(len=*), intent(in) :: fami, materi
        integer(kind=8), intent(in) :: kpg, ksp, imate
        real(kind=8), intent(in) :: t
        integer(kind=8), intent(out) :: n
        real(kind=8), intent(out) :: tau(ACR_NMAX), jt(ACR_NMAX), et, esh
        character(len=16) :: nomres(2*ACR_NMAX+2)
        real(kind=8) :: valres(2*ACR_NMAX+2)
        integer(kind=8) :: icodre(2*ACR_NMAX+2), i
        character(len=2) :: k2
!
        do i = 1, ACR_NMAX
            write (k2, '(I2)') i
            nomres(i) = 'TAUX_'//adjustl(k2)
            nomres(ACR_NMAX+i) = 'J'//adjustl(k2)
        end do
        nomres(2*ACR_NMAX+1) = 'E'
        nomres(2*ACR_NMAX+2) = 'RETRAIT'
        call rcvalb(fami, kpg, ksp, '+', imate, materi, 'BETON_FLUA_VIEIL', &
                    1, 'INST', [t], 2*ACR_NMAX+2, nomres, valres, icodre, 0)
        n = 0
        do i = 1, ACR_NMAX
            if (icodre(i) .ne. 0 .and. icodre(ACR_NMAX+i) .ne. 0) exit
            if (icodre(i) .ne. 0 .or. icodre(ACR_NMAX+i) .ne. 0) then
                call utmess('F', 'FLUVIEIL_1', si=i)
            end if
            n = i
            tau(i) = valres(i)
            jt(i) = valres(ACR_NMAX+i)
            if (tau(i) .le. 0.d0) call utmess('F', 'FLUVIEIL_2', si=i)
        end do
        et = 0.d0
        if (icodre(2*ACR_NMAX+1) .eq. 0) et = valres(2*ACR_NMAX+1)
        esh = 0.d0
        if (icodre(2*ACR_NMAX+2) .eq. 0) esh = valres(2*ACR_NMAX+2)
    end subroutine acr_read
!
! - Step: n units, tau, J and E at mid-step, dt, mechanical strain increment
!   deps (thermal and shrinkage removed), previous stress and variables.
!   With tang = .true. (prediction), the stress and variables are not
!   updated (sigp = sigm, vip = vim). Out: stress, variables, tangent.
!
    subroutine acr_integ(n, tau, jm, em, dt, deps, sigm, vim, sigp, vip, dsde, tang)
        integer(kind=8), intent(in) :: n
        real(kind=8), intent(in) :: tau(n), jm(n), em, dt, deps, sigm, vim(*)
        real(kind=8), intent(out) :: sigp, vip(*), dsde
        logical, intent(in) :: tang
        real(kind=8) :: beta(n), lam(n), den, hist, dsig
        integer(kind=8) :: i
!
        do i = 1, n
            if (dt .gt. 0.d0) then
                beta(i) = exp(-dt/tau(i))
                if (dt/tau(i) .gt. 1.d-8) then
                    lam(i) = tau(i)/dt*(1.d0-beta(i))
                else
                    lam(i) = 1.d0-0.5d0*dt/tau(i)
                end if
            else
                beta(i) = 1.d0
                lam(i) = 1.d0
            end if
        end do
        den = 1.d0/em
        hist = 0.d0
        do i = 1, n
            den = den+jm(i)*(1.d0-lam(i))
            hist = hist+(1.d0-beta(i))*vim(i)
        end do
        dsde = 1.d0/den
        if (tang) then
            sigp = sigm
            vip(1:ACR_NMAX+2) = vim(1:ACR_NMAX+2)
            return
        end if
        dsig = (deps-hist)/den
        sigp = sigm+dsig
        vip(1:ACR_NMAX+2) = vim(1:ACR_NMAX+2)
        do i = 1, n
            vip(i) = beta(i)*vim(i)+jm(i)*lam(i)*dsig
        end do
        vip(ACR_NMAX+1) = vim(ACR_NMAX+1)+deps-dsig/em
    end subroutine acr_integ
!
end module aging_creep_module
