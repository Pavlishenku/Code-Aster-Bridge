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

module wind_module
! ----------------------------------------------------------------------
!
!     Wind actions of EN 1991-1-4 (sections 4 and 8) and of its French
!     national annex (NF EN 1991-1-4/NA).
!
!     Basic velocity (4.1, 4.2): vb = cdir cseason cprob vb,0, with
!       cprob = ((1 - K ln(-ln(1-p))) / (1 - K ln(-ln 0.98)))^n, p = 1/T,
!       n = 0.5, K = 0.2 (EN recommended) or 0.15 (French annex, which gives
!       0.82 / 0.88 / 0.92 / 1.00 for T = 2 / 5 / 10 / 50 years).
!     Mean wind (4.3): cr(z) = kr ln(max(z, zmin)/z0), kr = 0.19 (z0/0.05)^0.07,
!       vm = cr co vb.
!     Turbulence (4.4): Iv = kI / (co ln(max(z, zmin)/z0)); the French annex
!       takes kI = 1 - 2e-4 (log10 z0 + 3)^6 and, for a complex orography
!       (the turbulence grows with co), Iv = kI / ln(max(z, zmin)/z0).
!     Peak pressure (4.5): qp = (1 + 7 Iv) rho vm^2 / 2, ce = qp / qb.
!     Bridge decks (8.3.1): cfx,0 of figure 8.3 as a function of b/dtot:
!       2.4 up to 0.5, linear down to 1.3 at 4; beyond, 1.3 (curve a,
!       construction phase or open parapets) or linear down to 1.0 at 5, then
!       1.0 (curve b, parapets, barrier or traffic). Increased by 3 % per degree
!       of transverse slope (at most 25 %), reduced by 0.5 % per degree of
!       inclination of the windward face (at most 30 %).
!
! ----------------------------------------------------------------------
    implicit none
    private
    public :: wnd_terrain, wnd_region, wnd_cprob, wnd_ki, wnd_profile, wnd_cfx0, wnd_cfx
!
contains
!
! ----------------------------------------------------------------------
!   Roughness length z0 and minimum height zmin of a terrain category
!   (EN table 4.1, French annex table 4.1(NA)). ok is false for a category
!   the annex does not define.
! ----------------------------------------------------------------------
    subroutine wnd_terrain(annex, cat, z0, zmin, ok)
        character(len=*), intent(in) :: annex, cat
        real(kind=8), intent(out) :: z0, zmin
        logical, intent(out) :: ok
!
        ok = .true.
        z0 = 0.d0
        zmin = 0.d0
        if (annex .eq. 'FR') then
            select case (cat)
            case ('0')
                z0 = 0.005d0
                zmin = 1.d0
            case ('II')
                z0 = 0.05d0
                zmin = 2.d0
            case ('IIIA')
                z0 = 0.2d0
                zmin = 5.d0
            case ('IIIB')
                z0 = 0.5d0
                zmin = 9.d0
            case ('IV')
                z0 = 1.d0
                zmin = 15.d0
            case default
                ok = .false.
            end select
        else
            select case (cat)
            case ('0')
                z0 = 0.003d0
                zmin = 1.d0
            case ('I')
                z0 = 0.01d0
                zmin = 1.d0
            case ('II')
                z0 = 0.05d0
                zmin = 2.d0
            case ('III')
                z0 = 0.3d0
                zmin = 5.d0
            case ('IV')
                z0 = 1.d0
                zmin = 10.d0
            case default
                ok = .false.
            end select
        end if
    end subroutine wnd_terrain
!
! ----------------------------------------------------------------------
!   Fundamental value vb,0 of a region of the French annex (figure 4.3(NA)
!   and its table for the overseas departments). ok is false otherwise.
! ----------------------------------------------------------------------
    subroutine wnd_region(region, vb0, ok)
        character(len=*), intent(in) :: region
        real(kind=8), intent(out) :: vb0
        logical, intent(out) :: ok
!
        ok = .true.
        select case (region)
        case ('1')
            vb0 = 22.d0
        case ('2')
            vb0 = 24.d0
        case ('3')
            vb0 = 26.d0
        case ('4')
            vb0 = 28.d0
        case ('GUADELOUPE')
            vb0 = 36.d0
        case ('MARTINIQUE')
            vb0 = 32.d0
        case ('REUNION')
            vb0 = 34.d0
        case ('GUYANE')
            vb0 = 17.d0
        case default
            vb0 = 0.d0
            ok = .false.
        end select
    end subroutine wnd_region
!
! ----------------------------------------------------------------------
!   Probability factor of a return period of t years (t > 1), equation 4.2.
! ----------------------------------------------------------------------
    function wnd_cprob(annex, t) result(cprob)
        character(len=*), intent(in) :: annex
        real(kind=8), intent(in) :: t
        real(kind=8) :: cprob
        real(kind=8) :: k, p
!
        k = 0.2d0
        if (annex .eq. 'FR') k = 0.15d0
        p = 1.d0/t
        cprob = sqrt((1.d0-k*log(-log(1.d0-p)))/(1.d0-k*log(-log(0.98d0))))
    end function wnd_cprob
!
! ----------------------------------------------------------------------
!   Turbulence factor kI (4.4(1) note 2).
! ----------------------------------------------------------------------
    function wnd_ki(annex, z0) result(ki)
        character(len=*), intent(in) :: annex
        real(kind=8), intent(in) :: z0
        real(kind=8) :: ki
!
        ki = 1.d0
        if (annex .eq. 'FR') ki = 1.d0-2.d-4*(log10(z0)+3.d0)**6
    end function wnd_ki
!
! ----------------------------------------------------------------------
!   Wind at height z: roughness factor, mean velocity, turbulence
!   intensity, peak velocity pressure. complex: the turbulence follows the
!   orography factor (French annex, complex orography).
! ----------------------------------------------------------------------
    subroutine wnd_profile(z, vb, z0, zmin, co, ki, rho, complex, cr, vm, iv, qp)
        real(kind=8), intent(in) :: z, vb, z0, zmin, co, ki, rho
        logical, intent(in) :: complex
        real(kind=8), intent(out) :: cr, vm, iv, qp
        real(kind=8) :: lnz
!
        lnz = log(max(z, zmin)/z0)
        cr = 0.19d0*(z0/0.05d0)**0.07d0*lnz
        vm = cr*co*vb
        if (complex) then
            iv = ki/lnz
        else
            iv = ki/(co*lnz)
        end if
        qp = (1.d0+7.d0*iv)*0.5d0*rho*vm*vm
    end subroutine wnd_profile
!
! ----------------------------------------------------------------------
!   Force coefficient cfx,0 of figure 8.3; curveb selects curve b.
! ----------------------------------------------------------------------
    function wnd_cfx0(bd, curveb) result(cfx0)
        real(kind=8), intent(in) :: bd
        logical, intent(in) :: curveb
        real(kind=8) :: cfx0
!
        if (bd .le. 0.5d0) then
            cfx0 = 2.4d0
        else if (bd .le. 4.d0) then
            cfx0 = 2.4d0-1.1d0*(bd-0.5d0)/3.5d0
        else if (.not. curveb) then
            cfx0 = 1.3d0
        else if (bd .le. 5.d0) then
            cfx0 = 1.3d0-0.3d0*(bd-4.d0)
        else
            cfx0 = 1.d0
        end if
    end function wnd_cfx0
!
! ----------------------------------------------------------------------
!   Force coefficient cfx (8.3.1(2) and (3)): slope is the transverse slope
!   of the deck (m/m), incl the inclination of the windward face to the
!   vertical (degrees).
! ----------------------------------------------------------------------
    function wnd_cfx(cfx0, slope, incl) result(cfx)
        real(kind=8), intent(in) :: cfx0, slope, incl
        real(kind=8) :: cfx
        real(kind=8) :: deg
!
        deg = atan(abs(slope))*45.d0/atan(1.d0)
        cfx = cfx0*min(1.d0+0.03d0*deg, 1.25d0)*max(1.d0-0.005d0*abs(incl), 0.7d0)
    end function wnd_cfx
!
end module wind_module
