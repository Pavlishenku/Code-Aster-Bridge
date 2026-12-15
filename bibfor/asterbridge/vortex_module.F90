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

module vortex_module
! ----------------------------------------------------------------------
!
!     Vortex shedding of EN 1991-1-4, annex E, approach 1 (E.1.5.2).
!
!     Parameters of the cross-section:
!       - Strouhal number of a rectangle with sharp corners versus d/b
!         (figure E.1), 0.5 <= d/b <= 10, no extrapolation;
!       - basic lateral force coefficient of a circular cylinder versus the
!         Reynolds number (figure E.2), linear in log(Re) between the corners
!         (3e5, 0.7), (5e5, 0.2), (5e6, 0.2), (1e7, 0.3);
!       - lateral force coefficient versus vcrit / vm (table E.3);
!       - effective correlation length versus the amplitude (table E.4);
!       - factor of galloping instability of a rectangle versus d/b (table E.7),
!         1/3 <= d/b <= 2, no extrapolation.
!     Mode shape along a chain of segments: abscissae s(1:n), values p(1:n),
!     linear between the nodes; exact integrals of |p| and p**2 on that
!     interpolation, half-waves between the zeros of p (regions), antinode of
!     a region at its node of largest |p|.
!
! ----------------------------------------------------------------------
    implicit none
    private
    public :: vtx_st_rect, vtx_clat0_circle, vtx_clat, vtx_lcorr, vtx_abs_int, vtx_sq_int
    public :: vtx_regions, vtx_window, vtx_ncycles, vtx_ag_rect
!
contains
!
! ----------------------------------------------------------------------
!   Strouhal number of a rectangular section (figure E.1); ok false outside
!   0.5 <= d/b <= 10.
! ----------------------------------------------------------------------
    function vtx_st_rect(db, ok) result(st)
        real(kind=8), intent(in) :: db
        logical, intent(out) :: ok
        real(kind=8) :: st
        real(kind=8), parameter :: x(7) = [0.5d0, 1.d0, 2.d0, 3.d0, 3.5d0, 5.d0, 10.d0]
        real(kind=8), parameter :: y(7) = [0.12d0, 0.12d0, 0.06d0, 0.06d0, 0.15d0, 0.11d0, 0.09d0]
        integer(kind=8) :: i
!
        st = 0.d0
        ok = db .ge. x(1) .and. db .le. x(7)
        if (.not. ok) return
        do i = 1, 6
            if (db .le. x(i+1)) exit
        end do
        st = y(i)+(y(i+1)-y(i))*(db-x(i))/(x(i+1)-x(i))
    end function vtx_st_rect
!
! ----------------------------------------------------------------------
!   Factor of galloping instability of a rectangular section (table E.7);
!   ok false outside 1/3 <= d/b <= 2.
! ----------------------------------------------------------------------
    function vtx_ag_rect(db, ok) result(ag)
        real(kind=8), intent(in) :: db
        logical, intent(out) :: ok
        real(kind=8) :: ag
        real(kind=8), parameter :: x(6) = [1.d0/3.d0, 0.5d0, 2.d0/3.d0, 1.d0, 1.5d0, 2.d0]
        real(kind=8), parameter :: y(6) = [0.4d0, 0.7d0, 1.d0, 1.2d0, 1.7d0, 2.d0]
        integer(kind=8) :: i
!
        ag = 0.d0
        ok = db .ge. x(1)*(1.d0-1.d-12) .and. db .le. x(6)
        if (.not. ok) return
        do i = 1, 5
            if (db .le. x(i+1)) exit
        end do
        ag = y(i)+(y(i+1)-y(i))*max(db-x(i), 0.d0)/(x(i+1)-x(i))
    end function vtx_ag_rect
!
! ----------------------------------------------------------------------
!   Basic lateral force coefficient of a circular cylinder (figure E.2).
! ----------------------------------------------------------------------
    function vtx_clat0_circle(re) result(c)
        real(kind=8), intent(in) :: re
        real(kind=8) :: c
        real(kind=8), parameter :: x(4) = [3.d5, 5.d5, 5.d6, 1.d7]
        real(kind=8), parameter :: y(4) = [0.7d0, 0.2d0, 0.2d0, 0.3d0]
        integer(kind=8) :: i
!
        if (re .le. x(1)) then
            c = y(1)
        else if (re .ge. x(4)) then
            c = y(4)
        else
            do i = 1, 3
                if (re .le. x(i+1)) exit
            end do
            c = y(i)+(y(i+1)-y(i))*log(re/x(i))/log(x(i+1)/x(i))
        end if
    end function vtx_clat0_circle
!
! ----------------------------------------------------------------------
!   Lateral force coefficient for the ratio r = vcrit / vm,Lj (table E.3).
! ----------------------------------------------------------------------
    function vtx_clat(r, c0) result(c)
        real(kind=8), intent(in) :: r, c0
        real(kind=8) :: c
!
        if (r .le. 0.83d0) then
            c = c0
        else if (r .lt. 1.25d0) then
            c = (3.d0-2.4d0*r)*c0
        else
            c = 0.d0
        end if
    end function vtx_clat
!
! ----------------------------------------------------------------------
!   Effective correlation length L / b for the amplitude y / b (table E.4).
! ----------------------------------------------------------------------
    function vtx_lcorr(yb) result(lb)
        real(kind=8), intent(in) :: yb
        real(kind=8) :: lb
!
        if (yb .lt. 0.1d0) then
            lb = 6.d0
        else if (yb .le. 0.6d0) then
            lb = 4.8d0+12.d0*yb
        else
            lb = 12.d0
        end if
    end function vtx_lcorr
!
! ----------------------------------------------------------------------
!   Integral of |p| over [a, b] (p linear between the nodes s).
! ----------------------------------------------------------------------
    function vtx_abs_int(s, p, a, b) result(v)
        real(kind=8), intent(in) :: s(:), p(:), a, b
        real(kind=8) :: v, x1, x2, y1, y2
        integer(kind=8) :: k
!
        v = 0.d0
        do k = 1, size(s)-1
            x1 = max(a, s(k))
            x2 = min(b, s(k+1))
            if (x2 .le. x1) cycle
            y1 = p(k)+(p(k+1)-p(k))*(x1-s(k))/(s(k+1)-s(k))
            y2 = p(k)+(p(k+1)-p(k))*(x2-s(k))/(s(k+1)-s(k))
            if (y1*y2 .ge. 0.d0) then
                v = v+0.5d0*(abs(y1)+abs(y2))*(x2-x1)
            else
                v = v+0.5d0*(y1*y1+y2*y2)/(abs(y1)+abs(y2))*(x2-x1)
            end if
        end do
    end function vtx_abs_int
!
! ----------------------------------------------------------------------
!   Integral of p**2 over the chain.
! ----------------------------------------------------------------------
    function vtx_sq_int(s, p) result(v)
        real(kind=8), intent(in) :: s(:), p(:)
        real(kind=8) :: v
        integer(kind=8) :: k
!
        v = 0.d0
        do k = 1, size(s)-1
            v = v+(s(k+1)-s(k))*(p(k)**2+p(k)*p(k+1)+p(k+1)**2)/3.d0
        end do
    end function vtx_sq_int
!
! ----------------------------------------------------------------------
!   Half-waves of p: region j spans [r1(j), r2(j)] between two zeros (or an
!   end), its antinode is the node ia(j) of largest |p|. Regions where p
!   vanishes are skipped.
! ----------------------------------------------------------------------
    subroutine vtx_regions(s, p, nreg, r1, r2, ia)
        real(kind=8), intent(in) :: s(:), p(:)
        integer(kind=8), intent(out) :: nreg
        real(kind=8), intent(out) :: r1(:), r2(:)
        integer(kind=8), intent(out) :: ia(:)
        integer(kind=8) :: k, n, kbest
        real(kind=8) :: start, best, z
!
        n = size(s)
        nreg = 0
        start = s(1)
        best = 0.d0
        kbest = 0
        do k = 1, n
            if (abs(p(k)) .gt. best) then
                best = abs(p(k))
                kbest = k
            end if
            if (k .eq. n) then
                z = s(n)
            else if (p(k)*p(k+1) .lt. 0.d0) then
                z = s(k)-p(k)*(s(k+1)-s(k))/(p(k+1)-p(k))
            else if (p(k+1) .eq. 0.d0 .and. p(k) .ne. 0.d0) then
                z = s(k+1)
            else
                cycle
            end if
            if (kbest .gt. 0) then
                nreg = nreg+1
                r1(nreg) = start
                r2(nreg) = z
                ia(nreg) = kbest
            end if
            start = z
            best = 0.d0
            kbest = 0
        end do
    end subroutine vtx_regions
!
! ----------------------------------------------------------------------
!   Correlation window of length l centred at the antinode sa, shifted to
!   stay inside the region [r1, r2] (and cut to it when longer).
! ----------------------------------------------------------------------
    subroutine vtx_window(sa, l, r1, r2, a, b)
        real(kind=8), intent(in) :: sa, l, r1, r2
        real(kind=8), intent(out) :: a, b
!
        if (l .ge. r2-r1) then
            a = r1
            b = r2
        else
            a = sa-0.5d0*l
            b = sa+0.5d0*l
            if (a .lt. r1) then
                a = r1
                b = r1+l
            else if (b .gt. r2) then
                b = r2
                a = r2-l
            end if
        end if
    end subroutine vtx_window
!
! ----------------------------------------------------------------------
!   Number of load cycles (E.10) over t seconds.
! ----------------------------------------------------------------------
    function vtx_ncycles(t, n, eps0, vcrit, v0) result(nc)
        real(kind=8), intent(in) :: t, n, eps0, vcrit, v0
        real(kind=8) :: nc, r2
!
        r2 = (vcrit/v0)**2
        nc = 2.d0*t*n*eps0*r2*exp(-r2)
    end function vtx_ncycles
!
end module vortex_module
