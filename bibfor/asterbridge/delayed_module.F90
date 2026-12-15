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

module delayed_module
! ----------------------------------------------------------------------
!
!     Time-dependent properties of concrete and prestressing steel from
!     the design codes, at constant temperature (20 degrees C, ages not
!     adjusted for temperature) and constant relative humidity:
!
!       DLY_EC2     EN 1992-1-1:2004, 3.1.2 (strength and modulus with time),
!                   3.1.4 and annex B (creep, drying and autogenous shrinkage);
!       DLY_FIB     fib Model Code 2010, 5.1.4, 5.1.7.2 and 5.1.9.4 (basic and
!                   drying creep, basic and drying shrinkage);
!       DLY_MC90    CEB MC90-99 as stated in ACI 209.2R-08, A.3 (creep A.3.3,
!                   autogenous and drying shrinkage A.3.2);
!       DLY_BPEL    BPEL 91 revised 99, 2.1.1 (fcj), 2.1.42 (Eij), annex 1
!                   3 and 4.2 (shrinkage and creep).
!
!     The creep coefficient phi(t, t0) of each code is referred to its own
!     modulus Eref, and the compliance is J(t, t0) = 1/E0(t0) + phi/Eref:
!       EC2   E0 = 1.05 Ecm(t0), Eref = 1.05 Ecm (tangent modulus Ec, 3.1.4);
!       fib   E0 = Eci(t0),      Eref = Eci (28 days);
!       MC90  E0 = Ecm(t0),      Eref = Ecm28;
!       BPEL  E0 = Eij(t0),      Eref = Ei28 (conventional instantaneous strain).
!
!     Units: strengths and moduli in MPa, ages in days, relative humidity in
!     percent, notional size h0 = 2 Ac/u in mm, mean radius rm = Ac/u in cm.
!     Shrinkage strains are negative (shortening).
!
!     Cement classes (cem): 1 = S, 2 = N, 3 = R of EN 1992-1-1 3.1.2(6), that
!     is SL, N or R, RS of CEB MC90 and 32.5 N; 32.5 R, 42.5 N; 42.5 R,
!     52.5 N, 52.5 R of fib MC2010.
!
! ----------------------------------------------------------------------
    implicit none
    private
    public :: dly_concrete, dly_fcm, dly_e, dly_e0, dly_eref, dly_phi, dly_comp, dly_shrink, &
              dly_relax_ec2, dly_relax_bpel, dly_rbpel, DLY_EC2, DLY_FIB, DLY_MC90, DLY_BPEL
!
    integer(kind=8), parameter :: DLY_EC2 = 1, DLY_FIB = 2, DLY_MC90 = 3, DLY_BPEL = 4
!
    type dly_concrete
        integer(kind=8) :: code = DLY_EC2
        integer(kind=8) :: cem = 2
! characteristic strength fck (fc28 for BPEL), relative humidity, notional
! size h0 [mm], mean radius rm [cm], age at the start of drying ts, ratio of
! bonded reinforcement rho_s (BPEL), aggregate factor alpha_E
        real(kind=8) :: fck = 0.d0, rh = 0.d0, h0 = 0.d0, rm = 0.d0, ts = 0.d0
        real(kind=8) :: rhos = 0.d0, alpe = 1.d0
    end type dly_concrete
!
contains
!
! - Mean strength fcm(28) [MPa]
!
    pure function fcm28(c) result(f)
        type(dly_concrete), intent(in) :: c
        real(kind=8) :: f
        f = c%fck+8.d0
    end function fcm28
!
! - Exponent s of beta_cc (EC2 3.1.2(6), MC90 table A.12, MC2010 table 5.1-9)
!
    pure function sexp(c) result(s)
        type(dly_concrete), intent(in) :: c
        real(kind=8) :: s
        real(kind=8), parameter :: tab(3) = [0.38d0, 0.25d0, 0.20d0]
        s = tab(c%cem)
        if (c%code .ne. DLY_EC2 .and. fcm28(c) .gt. 60.d0) s = 0.20d0
    end function sexp
!
    pure function beta_cc(c, t) result(b)
        type(dly_concrete), intent(in) :: c
        real(kind=8), intent(in) :: t
        real(kind=8) :: b
        b = exp(sexp(c)*(1.d0-sqrt(28.d0/t)))
    end function beta_cc
!
! - Loading age adjusted for the type of cement (EC2 B.9, MC90 A-81, MC2010 5.1-73)
!
    pure function t0adj(c, t0) result(ta)
        type(dly_concrete), intent(in) :: c
        real(kind=8), intent(in) :: t0
        real(kind=8) :: ta
        real(kind=8), parameter :: alp(3) = [-1.d0, 0.d0, 1.d0]
        ta = max(t0*(9.d0/(2.d0+t0**1.2d0)+1.d0)**alp(c%cem), 0.5d0)
    end function t0adj
!
! - BPEL fcj [MPa] (2.1.1): j/(4.76 + 0.83 j) fc28 if fc28 <= 40 MPa,
!   j/(1.40 + 0.95 j) fc28 above, fc28 beyond 28 days
!
    pure function fcj_bpel(c, j) result(f)
        type(dly_concrete), intent(in) :: c
        real(kind=8), intent(in) :: j
        real(kind=8) :: f
        if (j .ge. 28.d0) then
            f = c%fck
        else if (c%fck .le. 40.d0) then
            f = j/(4.76d0+0.83d0*j)*c%fck
        else
            f = j/(1.40d0+0.95d0*j)*c%fck
        end if
    end function fcj_bpel
!
! - Mean strength at age t [MPa] (BPEL: characteristic fcj)
!
    pure function dly_fcm(c, t) result(f)
        type(dly_concrete), intent(in) :: c
        real(kind=8), intent(in) :: t
        real(kind=8) :: f
        if (c%code .eq. DLY_BPEL) then
            f = fcj_bpel(c, t)
        else
            f = beta_cc(c, t)*fcm28(c)
        end if
    end function dly_fcm
!
! - Modulus at age t [MPa]: EC2 Ecm(t) (3.5), fib Eci(t) (5.1-56),
!   MC90 Ecm(t) (A-71), BPEL Eij (2.1.42)
!
    pure function dly_e(c, t) result(e)
        type(dly_concrete), intent(in) :: c
        real(kind=8), intent(in) :: t
        real(kind=8) :: e
        select case (c%code)
        case (DLY_EC2)
            e = c%alpe*22000.d0*(fcm28(c)/10.d0)**0.3d0*beta_cc(c, t)**0.3d0
        case (DLY_FIB, DLY_MC90)
            e = c%alpe*21500.d0*(fcm28(c)/10.d0)**(1.d0/3.d0)*sqrt(beta_cc(c, t))
        case default
            e = 11000.d0*fcj_bpel(c, t)**(1.d0/3.d0)
        end select
    end function dly_e
!
! - Instantaneous modulus at loading E0(t0) and reference modulus of phi
!
    pure function dly_e0(c, t0) result(e)
        type(dly_concrete), intent(in) :: c
        real(kind=8), intent(in) :: t0
        real(kind=8) :: e
        e = dly_e(c, t0)
        if (c%code .eq. DLY_EC2) e = 1.05d0*e
    end function dly_e0
!
    pure function dly_eref(c) result(e)
        type(dly_concrete), intent(in) :: c
        real(kind=8) :: e
        select case (c%code)
        case (DLY_EC2)
            e = 1.05d0*c%alpe*22000.d0*(fcm28(c)/10.d0)**0.3d0
        case (DLY_FIB, DLY_MC90)
            e = c%alpe*21500.d0*(fcm28(c)/10.d0)**(1.d0/3.d0)
        case default
            e = 11000.d0*c%fck**(1.d0/3.d0)
        end select
    end function dly_eref
!
! - Creep coefficient phi(t, t0), t >= t0
!
    pure function dly_phi(c, t, t0) result(phi)
        type(dly_concrete), intent(in) :: c
        real(kind=8), intent(in) :: t, t0
        real(kind=8) :: phi
        real(kind=8) :: fcm, ta, d, a1, a2, a3, phrh, bh, h, ks, kc, phb, phd, bdh, gam
        phi = 0.d0
        d = t-t0
        if (d .le. 0.d0) return
        fcm = fcm28(c)
        h = c%rh/100.d0
        ta = t0adj(c, t0)
        select case (c%code)
        case (DLY_EC2)
! annex B: B.1 to B.8, t0 adjusted (B.9) in B.5 only
            a1 = (35.d0/fcm)**0.7d0
            a2 = (35.d0/fcm)**0.2d0
            a3 = (35.d0/fcm)**0.5d0
            if (fcm .le. 35.d0) then
                phrh = 1.d0+(1.d0-h)/(0.1d0*c%h0**(1.d0/3.d0))
                bh = min(1.5d0*(1.d0+(0.012d0*c%rh)**18)*c%h0+250.d0, 1500.d0)
            else
                phrh = (1.d0+(1.d0-h)/(0.1d0*c%h0**(1.d0/3.d0))*a1)*a2
                bh = min(1.5d0*(1.d0+(0.012d0*c%rh)**18)*c%h0+250.d0*a3, 1500.d0*a3)
            end if
            phi = phrh*16.8d0/sqrt(fcm)/(0.1d0+ta**0.2d0)*(d/(bh+d))**0.3d0
        case (DLY_FIB)
! basic creep 5.1-64 to 5.1-66, drying creep 5.1-67 to 5.1-71
            phb = 1.8d0/fcm**0.7d0*log((30.d0/ta+0.035d0)**2*d+1.d0)
            a3 = sqrt(35.d0/fcm)
            bdh = min(1.5d0*c%h0+250.d0*a3, 1500.d0*a3)
            gam = 1.d0/(2.3d0+3.5d0/sqrt(ta))
            phd = 412.d0/fcm**1.4d0*(1.d0-h)/(0.1d0*c%h0/100.d0)**(1.d0/3.d0)/ &
                  (0.1d0+ta**0.2d0)*(d/(bdh+d))**gam
            phi = phb+phd
        case (DLY_MC90)
! A-74 to A-84, t0 adjusted (A-81) in A-78 only
            a1 = (35.d0/fcm)**0.7d0
            a2 = (35.d0/fcm)**0.2d0
            a3 = (35.d0/fcm)**0.5d0
            phrh = (1.d0+(1.d0-h)*a1/(0.1d0*c%h0/100.d0)**(1.d0/3.d0))*a2
            bh = min(150.d0*(1.d0+(1.2d0*h)**18)*c%h0/100.d0+250.d0*a3, 1500.d0*a3)
            phi = phrh*5.3d0/sqrt(fcm/10.d0)/(0.1d0+ta**0.2d0)*(d/(bh+d))**0.3d0
        case default
! annex 1, 4.2: Kfl = ks (ke + kc k(t1)), f = sqrt(d)/(sqrt(d) + 5 sqrt(rm))
            ks = 1.d0/(1.d0+20.d0*c%rhos)
            kc = (120.d0-c%rh)/30.d0+2.d0/3.d0*(100.d0-c%rh)/(20.d0+c%rm)
            phi = ks*(0.4d0+kc*100.d0/(100.d0+t0))*sqrt(d)/(sqrt(d)+5.d0*sqrt(c%rm))
        end select
    end function dly_phi
!
! - Compliance J(t, t0) [1/MPa]
!
    pure function dly_comp(c, t, t0) result(j)
        type(dly_concrete), intent(in) :: c
        real(kind=8), intent(in) :: t, t0
        real(kind=8) :: j
        j = 1.d0/dly_e0(c, t0)+dly_phi(c, t, t0)/dly_eref(c)
    end function dly_comp
!
! - Shrinkage at age t: autogenous eca, drying ecd (BPEL: whole shrinkage in
!   ecd, eca = 0). ok = .false. when the relative humidity is below the
!   40 % of the domain of the drying laws (EC2 3.1.4(2), fib 5.1-81, MC90 A-65)
!
    pure subroutine dly_shrink(c, t, eca, ecd, ok)
        type(dly_concrete), intent(in) :: c
        real(kind=8), intent(in) :: t
        real(kind=8), intent(out) :: eca, ecd
        logical, intent(out) :: ok
        real(kind=8) :: fcm, h, d, kh, brh, bs1, e0
        real(kind=8), parameter :: ad1(3) = [3.d0, 4.d0, 6.d0], alpbs(3) = [800.d0, 700.d0, 600.d0]
        real(kind=8), parameter :: ec2d2(3) = [0.13d0, 0.12d0, 0.11d0]
        real(kind=8), parameter :: mc90d2(3) = [0.13d0, 0.12d0, 0.12d0]
        real(kind=8), parameter :: fibd2(3) = [0.013d0, 0.012d0, 0.012d0]
        ok = .true.
        eca = 0.d0
        ecd = 0.d0
        fcm = fcm28(c)
        h = c%rh/100.d0
        d = max(t-c%ts, 0.d0)
        select case (c%code)
        case (DLY_EC2)
! 3.1.4(6), (3.9) to (3.13), table 3.3, annex B.2
            ok = h .ge. 0.4d0
            eca = -2.5d0*(c%fck-10.d0)*1.d-6*(1.d0-exp(-0.2d0*sqrt(t)))
            if (c%h0 .le. 100.d0) then
                kh = 1.d0
            else if (c%h0 .le. 200.d0) then
                kh = 1.d0-0.15d0*(c%h0-100.d0)/100.d0
            else if (c%h0 .le. 300.d0) then
                kh = 0.85d0-0.10d0*(c%h0-200.d0)/100.d0
            else if (c%h0 .le. 500.d0) then
                kh = 0.75d0-0.05d0*(c%h0-300.d0)/200.d0
            else
                kh = 0.70d0
            end if
            e0 = 0.85d0*(220.d0+110.d0*ad1(c%cem))*exp(-ec2d2(c%cem)*fcm/10.d0)*1.d-6* &
                 1.55d0*(1.d0-h**3)
            ecd = -d/(d+0.04d0*sqrt(c%h0**3))*kh*e0
        case (DLY_FIB, DLY_MC90)
! fib 5.1-76 to 5.1-83; MC90-99 A-61 to A-69 (same laws, MC90 alpha_ds2
! of table A.11 with fcm/fcm0 in the exponent)
            bs1 = min((35.d0/fcm)**0.1d0, 1.d0)
            if (h .ge. 0.99d0*bs1) then
                brh = 0.25d0
            else if (h .ge. 0.4d0) then
                brh = -1.55d0*(1.d0-h**3)
            else
                ok = .false.
                brh = 0.d0
            end if
            eca = -alpbs(c%cem)*((0.1d0*fcm)/(6.d0+0.1d0*fcm))**2.5d0*1.d-6* &
                  (1.d0-exp(-0.2d0*sqrt(t)))
            if (c%code .eq. DLY_FIB) then
                e0 = (220.d0+110.d0*ad1(c%cem))*exp(-fibd2(c%cem)*fcm)*1.d-6
                ecd = e0*brh*sqrt(d/(0.035d0*c%h0**2+d))
            else
                e0 = (220.d0+110.d0*ad1(c%cem))*exp(-mc90d2(c%cem)*fcm/10.d0)*1.d-6
                ecd = e0*brh*sqrt(d/(350.d0*(c%h0/100.d0)**2+d))
            end if
        case default
! annex 1, 3.2: er = ks e0, e0 = (100 - rho_h)(6 + 80/(10 + 3 rm)) 1e-6,
! r(t) = t/(t + 9 rm) from casting
            e0 = (100.d0-c%rh)*(6.d0+80.d0/(10.d0+3.d0*c%rm))*1.d-6
            ecd = -e0/(1.d0+20.d0*c%rhos)*dly_rbpel(c, t)
        end select
    end subroutine dly_shrink
!
! - BPEL time law r(t) = t/(t + 9 rm) (2.1.51; 3.3.24 for the losses)
!
    pure function dly_rbpel(c, t) result(r)
        type(dly_concrete), intent(in) :: c
        real(kind=8), intent(in) :: t
        real(kind=8) :: r
        r = 0.d0
        if (t .gt. 0.d0) r = t/(t+9.d0*c%rm)
    end function dly_rbpel
!
! - Relaxation loss ratio d_sigma_pr/sigma_pi of EN 1992-1-1 3.3.2(7),
!   (3.28) to (3.30): class, rho_1000 [%], mu = sigma_pi/fpk, hours after tensioning
!
    pure function dly_relax_ec2(cls, rho, mu, hours) result(r)
        integer(kind=8), intent(in) :: cls
        real(kind=8), intent(in) :: rho, mu, hours
        real(kind=8) :: r
        real(kind=8), parameter :: k(3) = [5.39d0, 0.66d0, 1.98d0], a(3) = [6.7d0, 9.1d0, 8.d0]
        r = 0.d0
        if (hours .le. 0.d0) return
        r = k(cls)*rho*exp(a(cls)*mu)*(hours/1000.d0)**(0.75d0*(1.d0-mu))*1.d-5
    end function dly_relax_ec2
!
! - Final relaxation loss ratio of BPEL 91 3.3.23: 6/100 rho_1000 (mu - mu0)
!
    pure function dly_relax_bpel(rho, mu, mu0) result(r)
        real(kind=8), intent(in) :: rho, mu, mu0
        real(kind=8) :: r
        r = max(0.06d0*rho*(mu-mu0), 0.d0)
    end function dly_relax_bpel
!
end module delayed_module
