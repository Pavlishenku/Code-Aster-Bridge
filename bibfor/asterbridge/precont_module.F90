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

module precont_module
! ----------------------------------------------------------------------
!
!     Prestressing tendon along a path of beam elements.
!
!     Trace: one eccentricity component e(s) given at points s_1 < ... <
!     s_n, with an optional slope at each point. Each interval is a cubic
!     in t = s - s_i, built from left to right:
!       - slopes known at both ends (given, or carried over from the
!         previous interval): cubic Hermite interpolation;
!       - slope known at the left end only: parabola, whose end slope
!         2 (e_i+1 - e_i) / h - e'_i is carried over to the next interval
!         (C1 chain of parabolas);
!       - slope given at the right end only: parabola from the right;
!       - no slope: straight line (a kink at its ends, a deviator).
!
!     Anchorage draw-in (symmetry rule of the BPEL, also that of
!     DEFI_CABLE_BP): over the slipping length lambda measured from the
!     anchor, the tension after draw-in is 2 c - P(s), with c = P(lambda)
!     and int_0^lambda 2 (P - c) ds = g Ep Ap. The tension is piecewise
!     linear between the given abscissae, so that the integral is exact,
!     and may jump at a repeated abscissa (friction of a kink); lambda is
!     added as a new abscissa. When the slipping length exceeds
!     the tendon (single active anchor), the whole tendon slips:
!     c = (int_0^L P ds - g Ep Ap / 2) / L.
!
! ----------------------------------------------------------------------
    implicit none
    private
    public :: prc_trace, prc_cubic, prc_inflection, prc_drawin
!
contains
!
! Cubic coefficients cf(1:4, i) of each interval, e = sum cf(k) t**(k-1)
    subroutine prc_trace(np, s, v, given, slope, cf)
        integer(kind=8), intent(in) :: np
        real(kind=8), intent(in) :: s(np), v(np), slope(np)
        logical, intent(in) :: given(np)
        real(kind=8), intent(out) :: cf(4, np-1)
        integer(kind=8) :: i
        logical :: known(np)
        real(kind=8) :: d(np), h, dl, d0, d1
!
        known = given
        d = 0.d0
        where (given) d = slope
        do i = 1, np-1
            h = s(i+1)-s(i)
            dl = (v(i+1)-v(i))/h
            cf(:, i) = 0.d0
            cf(1, i) = v(i)
            if (known(i) .and. given(i+1)) then
                d0 = d(i)
                d1 = slope(i+1)
                cf(2, i) = d0
                cf(3, i) = (3.d0*dl-2.d0*d0-d1)/h
                cf(4, i) = (d0+d1-2.d0*dl)/h**2
            else if (known(i)) then
                d0 = d(i)
                cf(2, i) = d0
                cf(3, i) = (dl-d0)/h
                known(i+1) = .true.
                d(i+1) = 2.d0*dl-d0
            else if (given(i+1)) then
                d1 = slope(i+1)
                cf(3, i) = (d1-dl)/h
                cf(2, i) = 2.d0*dl-d1
            else
                cf(2, i) = dl
            end if
        end do
    end subroutine prc_trace
!
! Value, first and second derivatives of a cubic at t
    subroutine prc_cubic(c, t, e, e1, e2)
        real(kind=8), intent(in) :: c(4), t
        real(kind=8), intent(out) :: e, e1, e2
        e = c(1)+t*(c(2)+t*(c(3)+t*c(4)))
        e1 = c(2)+t*(2.d0*c(3)+3.d0*t*c(4))
        e2 = 2.d0*c(3)+6.d0*t*c(4)
    end subroutine prc_cubic
!
! Inflection point of a cubic inside (0, h), or -1
    function prc_inflection(c, h) result(t)
        real(kind=8), intent(in) :: c(4), h
        real(kind=8) :: t
        t = -1.d0
        if (c(4) .eq. 0.d0) return
        t = -c(3)/(3.d0*c(4))
        if (t .le. 1.d-9*h .or. t .ge. h*(1.d0-1.d-9)) t = -1.d0
    end function prc_inflection
!
! Draw-in of an anchor at the start (fromstart) or the end of the
! piecewise linear tension (x, p): target = g Ep Ap. On return lambda is
! the slipping length and ier = 1 when the slipping zone would pass an
! interior minimum of the tension (both ends tensioned), 2 when the
! tension would not stay positive.
    subroutine prc_drawin(x, p, target, fromstart, lambda, ier)
        real(kind=8), allocatable, intent(inout) :: x(:), p(:)
        real(kind=8), intent(in) :: target
        logical, intent(in) :: fromstart
        real(kind=8), intent(out) :: lambda
        integer(kind=8), intent(out) :: ier
        real(kind=8), allocatable :: xr(:), pr(:), xn(:), pn(:)
        real(kind=8) :: lt, x0, c, clo, chi, xc, area
        integer(kind=8) :: n, kmin, k, it, m
!
        ier = 0
        lambda = 0.d0
        n = size(x)
        lt = x(n)-x(1)
        x0 = x(1)
        allocate (xr(n), pr(n))
        if (fromstart) then
            xr = x-x(1)
            pr = p
        else
            xr = x(n)-x(n:1:-1)
            pr = p(n:1:-1)
        end if
! first local minimum
        kmin = n
        do k = 1, n-1
            if (pr(k+1) .gt. pr(k)) then
                kmin = k
                exit
            end if
        end do
        call slip_area(pr(kmin), area, xc, m)
        if (area .ge. target) then
            clo = pr(kmin)
            chi = pr(1)
            do it = 1, 200
                c = 0.5d0*(clo+chi)
                call slip_area(c, area, xc, m)
                if (area .gt. target) then
                    clo = c
                else
                    chi = c
                end if
                if (chi-clo .le. epsilon(1.d0)*abs(chi)) exit
            end do
            c = 0.5d0*(clo+chi)
            call slip_area(c, area, xc, m)
        else if (kmin .eq. n) then
            area = 0.d0
            do k = 1, n-1
                area = area+0.5d0*(pr(k)+pr(k+1))*(xr(k+1)-xr(k))
            end do
            c = (area-0.5d0*target)/lt
            xc = lt
            m = n+1
        else
            ier = 1
            return
        end if
        if (2.d0*c-pr(1) .le. 0.d0 .or. c .le. 0.d0) then
            ier = 2
            return
        end if
        lambda = xc
! mirrored tension before the first abscissa m where P <= c, the point
! (xc, c), the tension unchanged from m on (a jump at a kink is kept)
        allocate (xn(n+1), pn(n+1))
        k = 0
        do it = 1, min(m-1, n)
            k = k+1
            xn(k) = xr(it)
            pn(k) = 2.d0*c-pr(it)
        end do
        if (m .le. n) then
            k = k+1
            xn(k) = xc
            pn(k) = c
            do it = m, n
                k = k+1
                xn(k) = xr(it)
                pn(k) = pr(it)
            end do
        end if
        deallocate (x, p)
        allocate (x(k), p(k))
        if (fromstart) then
            x = x0+xn(1:k)
            p = pn(1:k)
        else
            x = x0+lt-xn(k:1:-1)
            p = pn(k:1:-1)
        end if
!
    contains
!
! area of 2 (P - c) over the slipping zone, its length xc and the index
! m of the first abscissa with P <= c (n + 1 if none: whole tendon)
        subroutine slip_area(cc, a, xcc, mm)
            real(kind=8), intent(in) :: cc
            real(kind=8), intent(out) :: a, xcc
            integer(kind=8), intent(out) :: mm
            integer(kind=8) :: j
            real(kind=8) :: r
            a = 0.d0
            xcc = xr(n)
            mm = n+1
            do j = 2, n
                if (pr(j) .le. cc) then
                    r = 1.d0
                    if (pr(j-1)-pr(j) .gt. 0.d0) r = (pr(j-1)-cc)/(pr(j-1)-pr(j))
                    xcc = xr(j-1)+r*(xr(j)-xr(j-1))
                    a = a+(pr(j-1)-cc)*(xcc-xr(j-1))
                    mm = j
                    return
                end if
                a = a+(pr(j-1)+pr(j)-2.d0*cc)*(xr(j)-xr(j-1))
            end do
        end subroutine slip_area
!
    end subroutine prc_drawin
!
end module precont_module
