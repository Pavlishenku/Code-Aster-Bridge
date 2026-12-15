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
!
module trafic_module
!
! --------------------------------------------------------------------------------------------------
!
!   AsterBridge - placement of traffic loads (CALC_TRAFIC)
!
!   Numerical kernels without any data structure of code_aster:
!     - piecewise linear functions (value, integral), zero outside their interval;
!       an abscissa given twice carries a jump: pl_eval gives the value after it
!       (larger abscissae), pl_eval_left the value before it;
!     - vehicles of axles along a file: one axle line per axle (its load
!       included), optional footprint length; up to m vehicles per file, their
!       references at least `pitch` apart (exact search, veh_file_extremes);
!     - files across a carriageway: k files whose centres are at least the file
!       width apart, coefficient by number of loaded files (file_set_extremes);
!     - files side by side: the vehicles of every loaded file at the same
!       abscissae (front_extremes);
!     - integral of the favourable part of a bilinear surface over a
!       rectangle (surf_sign_integral), exact where the sign is uniform.
!
! --------------------------------------------------------------------------------------------------
!
    implicit none
    private
    public :: pl_eval, pl_eval_left, pl_integ, veh_eval, veh_file_extremes, file_set_extremes
    public :: front_extremes, surf_sign_integral, surf_sign_detail, sort_unique
!
contains
!
! --------------------------------------------------------------------------------------------------
! Value at xx of the piecewise linear function (x, y), zero outside [x(1), x(n)]
!
    function pl_eval(n, x, y, xx) result(v)
        integer(kind=8), intent(in) :: n
        real(kind=8), intent(in) :: x(n), y(n), xx
        real(kind=8) :: v
        integer(kind=8) :: lo, hi, mid
        v = 0.d0
        if (n .lt. 1) return
        if (xx .lt. x(1) .or. xx .gt. x(n)) return
        if (n .eq. 1) then
            v = y(1)
            return
        end if
        lo = 1
        hi = n
        do while (hi-lo .gt. 1)
            mid = (lo+hi)/2
            if (x(mid) .le. xx) then
                lo = mid
            else
                hi = mid
            end if
        end do
        if (x(hi) .eq. x(lo)) then
            v = y(lo)
        else
            v = y(lo)+(y(hi)-y(lo))*(xx-x(lo))/(x(hi)-x(lo))
        end if
    end function pl_eval
!
! --------------------------------------------------------------------------------------------------
! Value before a jump: at an abscissa given twice, the first value; elsewhere pl_eval
!
    function pl_eval_left(n, x, y, xx) result(v)
        integer(kind=8), intent(in) :: n
        real(kind=8), intent(in) :: x(n), y(n), xx
        real(kind=8) :: v
        integer(kind=8) :: lo, hi, mid
        v = pl_eval(n, x, y, xx)
        if (n .lt. 2) return
        if (xx .lt. x(1) .or. xx .gt. x(n)) return
        lo = 1
        hi = n
        do while (hi-lo .gt. 1)
            mid = (lo+hi)/2
            if (x(mid) .le. xx) then
                lo = mid
            else
                hi = mid
            end if
        end do
        if (x(hi) .eq. xx) lo = hi
        if (x(lo) .ne. xx) return
        do while (lo .gt. 1)
            if (x(lo-1) .ne. xx) exit
            lo = lo-1
        end do
        v = y(lo)
    end function pl_eval_left
!
! --------------------------------------------------------------------------------------------------
! Integral over [a, b] (a <= b) of the piecewise linear function, exact
!
    function pl_integ(n, x, y, a, b) result(v)
        integer(kind=8), intent(in) :: n
        real(kind=8), intent(in) :: x(n), y(n), a, b
        real(kind=8) :: v
        integer(kind=8) :: i
        real(kind=8) :: lo, hi
        v = 0.d0
        do i = 1, n-1
            lo = max(a, x(i))
            hi = min(b, x(i+1))
            if (hi .le. lo) cycle
            v = v+0.5d0*(hi-lo)*(pl_eval(n, x, y, lo)+pl_eval(n, x, y, hi))
        end do
    end function pl_integ
!
! --------------------------------------------------------------------------------------------------
! Effect of one vehicle whose reference stands at r: axle a at r + d(a) on its
! own line h(:, a) (load included); a footprint of length il(a) > 0 spreads the
! axle uniformly over [r + d(a) - il(a)/2, r + d(a) + il(a)/2]
!
    function veh_eval(n, gx, h, nax, d, il, r, left) result(t)
        integer(kind=8), intent(in) :: n, nax
        real(kind=8), intent(in) :: gx(n), h(n, nax), d(nax), il(nax), r
        logical, intent(in), optional :: left
        real(kind=8) :: t
        integer(kind=8) :: a
        real(kind=8) :: xa
        logical :: lleft
        lleft = .false.
        if (present(left)) lleft = left
        t = 0.d0
        do a = 1, nax
            xa = r+d(a)
            if (il(a) .gt. 0.d0) then
                t = t+pl_integ(n, gx, h(1, a), xa-0.5d0*il(a), xa+0.5d0*il(a))/il(a)
            else if (lleft) then
                t = t+pl_eval_left(n, gx, h(1, a), xa)
            else
                t = t+pl_eval(n, gx, h(1, a), xa)
            end if
        end do
    end function veh_eval
!
! --------------------------------------------------------------------------------------------------
! Extremes of up to m vehicles in one file, references at least `pitch` apart.
!
! The effect T(r) of one vehicle is piecewise linear in r (point axles), with
! breakpoints where an axle meets a vertex of its line, or piecewise quadratic
! (footprints), with breakpoints where a footprint end meets a vertex. The sum
! of the effects of the vehicles, under the constraints r(k+1) - r(k) >= pitch,
! is linear (resp. separable quadratic) on each cell of the arrangement: an
! optimum of the linear case lies on a vertex, where each reference is on a
! breakpoint or chained at exactly `pitch` to a neighbour, the chain anchored
! on a breakpoint. The candidates are therefore the breakpoints (and, with
! footprints, the vertices of the parabola of each piece) shifted by k pitch,
! |k| < m; a dynamic programme over the sorted candidates picks the best set
! of at most m vehicles (a vehicle is only loaded where it counts). Exact for
! point axles; with footprints the optimum over these candidates.
!
    subroutine veh_file_extremes(n, gx, h, nax, d, il, m, pitch, emax, emin, nmx, pmx, &
                                 nmn, pmn)
        integer(kind=8), intent(in) :: n, nax, m
        real(kind=8), intent(in) :: gx(n), h(n, nax), d(nax), il(nax), pitch
        real(kind=8), intent(out) :: emax, emin
        integer(kind=8), intent(out) :: nmx, nmn
        real(kind=8), intent(out) :: pmx(m), pmn(m)
        integer(kind=8) :: j, a, nb, nc, k, i, nbase
        real(kind=8), allocatable :: c(:), base(:), t(:), tl(:), tu(:)
        logical :: lfoot
        real(kind=8) :: ea, eb, em, a2, b1, u, hh, rm
!
        lfoot = any(il(1:nax) .gt. 0.d0)
        nb = n*nax
        if (lfoot) nb = 3*n*nax
        allocate (base(2*nb+1))
        nb = 0
        do j = 1, n
            do a = 1, nax
                nb = nb+1
                base(nb) = gx(j)-d(a)
                if (il(a) .gt. 0.d0) then
                    nb = nb+1
                    base(nb) = gx(j)-d(a)-0.5d0*il(a)
                    nb = nb+1
                    base(nb) = gx(j)-d(a)+0.5d0*il(a)
                end if
            end do
        end do
        call sort_unique(nb, base)
        nbase = nb
        if (lfoot) then
            nb = nbase
            do i = 2, nbase
                ea = veh_eval(n, gx, h, nax, d, il, base(i-1))
                eb = veh_eval(n, gx, h, nax, d, il, base(i))
                hh = 0.5d0*(base(i)-base(i-1))
                rm = base(i-1)+hh
                em = veh_eval(n, gx, h, nax, d, il, rm)
                a2 = 0.5d0*(ea+eb)-em
                b1 = 0.5d0*(eb-ea)
                if (abs(a2) .gt. 0.d0) then
                    u = -b1/(2.d0*a2)
                    if (abs(u) .lt. 1.d0) then
                        nb = nb+1
                        base(nb) = rm+u*hh
                    end if
                end if
            end do
            call sort_unique(nb, base)
            nbase = nb
        end if
! - shifts by k pitch, |k| < m
        allocate (c(nbase*(2*m-1)))
        nc = 0
        do k = -(m-1), m-1
            do i = 1, nbase
                nc = nc+1
                c(nc) = base(i)+dble(k)*pitch
            end do
        end do
        call sort_unique(nc, c)
! - at a jump of a line, the vehicle just before (all axles on their left
!   limits) or just after it
        allocate (t(nc), tl(nc), tu(nc))
        do i = 1, nc
            t(i) = veh_eval(n, gx, h, nax, d, il, c(i))
            tl(i) = veh_eval(n, gx, h, nax, d, il, c(i), .true.)
            tu(i) = max(t(i), tl(i))
            tl(i) = min(t(i), tl(i))
        end do
        call chain_dp(nc, c, tu, m, pitch, 1.d0, emax, nmx, pmx)
        call chain_dp(nc, c, tl, m, pitch, -1.d0, emin, nmn, pmn)
        emin = -emin
        deallocate (base, c, t, tl, tu)
    end subroutine veh_file_extremes
!
! --------------------------------------------------------------------------------------------------
! Best sum of s*t(j) over at most m sorted positions at least `pitch` apart
! (0 when nothing is worth loading); positions returned ascending
!
    subroutine chain_dp(nc, c, t, m, pitch, s, best, nsel, psel)
        integer(kind=8), intent(in) :: nc, m
        real(kind=8), intent(in) :: c(nc), t(nc), pitch, s
        real(kind=8), intent(out) :: best
        integer(kind=8), intent(out) :: nsel
        real(kind=8), intent(out) :: psel(m)
        real(kind=8), allocatable :: f(:, :), pm(:)
        integer(kind=8), allocatable :: prev(:, :), ipm(:), idx(:)
        integer(kind=8) :: j, k, i, jb, kb, p
        real(kind=8) :: tol
        allocate (f(nc, m), prev(nc, m), pm(nc), ipm(nc), idx(nc))
! - idx(j): last candidate at least pitch before c(j)
        i = 0
        do j = 1, nc
            tol = 1.d-9*max(1.d0, abs(c(j)))
            do while (i .lt. nc)
                if (c(i+1) .gt. c(j)-pitch+tol) exit
                i = i+1
            end do
            idx(j) = i
        end do
        best = 0.d0
        jb = 0
        kb = 0
        do j = 1, nc
            f(j, 1) = s*t(j)
            prev(j, 1) = 0
            if (f(j, 1) .gt. best) then
                best = f(j, 1)
                jb = j
                kb = 1
            end if
        end do
        do k = 2, m
            pm(1) = f(1, k-1)
            ipm(1) = 1
            do i = 2, nc
                pm(i) = pm(i-1)
                ipm(i) = ipm(i-1)
                if (f(i, k-1) .gt. pm(i)) then
                    pm(i) = f(i, k-1)
                    ipm(i) = i
                end if
            end do
            do j = 1, nc
                f(j, k) = s*t(j)
                prev(j, k) = 0
                if (idx(j) .ge. 1) then
                    if (pm(idx(j)) .gt. 0.d0) then
                        f(j, k) = f(j, k)+pm(idx(j))
                        prev(j, k) = ipm(idx(j))
                    end if
                end if
                if (f(j, k) .gt. best) then
                    best = f(j, k)
                    jb = j
                    kb = k
                end if
            end do
        end do
        nsel = 0
        j = jb
        k = kb
        do while (j .gt. 0 .and. k .gt. 0)
            nsel = nsel+1
            psel(nsel) = c(j)
            p = prev(j, k)
            j = p
            k = k-1
        end do
! - ascending order
        do i = 1, nsel/2
            tol = psel(i)
            psel(i) = psel(nsel+1-i)
            psel(nsel+1-i) = tol
        end do
        deallocate (f, prev, pm, ipm, idx)
    end subroutine chain_dp
!
! --------------------------------------------------------------------------------------------------
! Files across the carriageway: exactly k files (k = 1..kmax), centres yc
! sorted, at least w apart, value f(j) for a file centred at yc(j); the
! loading of k files is coef(k) times the sum. Returns the most unfavourable
! (s = 1: maximum, s = -1: minimum, 0 for an empty carriageway), the number of
! files and the indices of their centres. The candidates being the breakpoints of the file
! effect shifted by multiples of w, the dynamic programme is exact on them.
!
    subroutine file_set_extremes(nc, yc, f, w, kmax, coef, s, best, kbest, isel)
        integer(kind=8), intent(in) :: nc, kmax
        real(kind=8), intent(in) :: yc(nc), f(nc), w, coef(kmax), s
        real(kind=8), intent(out) :: best
        integer(kind=8), intent(out) :: kbest
        integer(kind=8), intent(out) :: isel(kmax)
        real(kind=8), parameter :: ninf = -1.d300
        real(kind=8), allocatable :: g(:, :), pm(:)
        integer(kind=8), allocatable :: prev(:, :), ipm(:), idx(:)
        integer(kind=8) :: j, k, i, jb, n
        real(kind=8) :: tol, sk, v
        allocate (g(nc, kmax), prev(nc, kmax), pm(nc), ipm(nc), idx(nc))
        i = 0
        do j = 1, nc
            tol = 1.d-9*max(1.d0, abs(yc(j)))
            do while (i .lt. nc)
                if (yc(i+1) .gt. yc(j)-w+tol) exit
                i = i+1
            end do
            idx(j) = i
        end do
        best = 0.d0
        kbest = 0
        do k = 1, kmax
            if (k .gt. 1) then
                pm(1) = g(1, k-1)
                ipm(1) = 1
                do i = 2, nc
                    pm(i) = pm(i-1)
                    ipm(i) = ipm(i-1)
                    if (g(i, k-1) .gt. pm(i)) then
                        pm(i) = g(i, k-1)
                        ipm(i) = i
                    end if
                end do
            end if
            sk = ninf
            jb = 0
            do j = 1, nc
                if (k .eq. 1) then
                    g(j, k) = s*f(j)
                    prev(j, k) = 0
                else
                    g(j, k) = ninf
                    prev(j, k) = 0
                    if (idx(j) .ge. 1) then
                        if (pm(idx(j)) .gt. ninf) then
                            g(j, k) = s*f(j)+pm(idx(j))
                            prev(j, k) = ipm(idx(j))
                        end if
                    end if
                end if
                if (g(j, k) .gt. sk) then
                    sk = g(j, k)
                    jb = j
                end if
            end do
            if (jb .eq. 0) cycle
            v = coef(k)*sk
            if (v .gt. best) then
                best = v
                kbest = k
                n = 0
                j = jb
                i = k
                do while (j .gt. 0 .and. i .gt. 0)
                    n = n+1
                    isel(k+1-n) = j
                    j = prev(j, i)
                    i = i-1
                end do
            end if
        end do
        best = s*best
        deallocate (g, prev, pm, ipm, idx)
    end subroutine file_set_extremes
!
! --------------------------------------------------------------------------------------------------
! Files side by side (homologous vehicles of the loaded files abreast, Fascicule 61
! titre II art. 5.2 and 5.3): every loaded file carries the same chain of at most
! m vehicles, references rc(j(1)) < rc(j(2)) < ... at least `pitch` apart, the
! same in every file. tt(i, j) is the effect of one vehicle of reference rc(j) in
! a file centred at yc(i). For a chain, the file effect is g(i) = sum over the
! chain of tt(i, j) and the files are chosen by file_set_extremes.
!
! The effect being multilinear in the references and the file centres (piecewise
! linear in each, point wheels), an optimum lies where each reference is a
! candidate of rc (breakpoints shifted by multiples of pitch) and each centre a
! candidate of yc: the enumeration of the chains over rc is then exact. It is a
! branch and bound: with F+(g) the best set of files on the favourable part of
! g, F(g + sum of tt(:, j)) <= F+(g) + sum of F+(tt(:, j)), which bounds every
! extension of a chain by the largest F+ of the remaining references.
! Returns best (signed, 0 when nothing is unfavourable), the number of files
! and their indices in yc, the chain (nsel references, ascending).
!
    subroutine front_extremes(nc, yc, w, kmax, coef, nr, rc, tt, m, pitch, s, best, kbest, &
                              isel, nsel, psel)
        integer(kind=8), intent(in) :: nc, kmax, nr, m
        real(kind=8), intent(in) :: yc(nc), w, coef(kmax), rc(nr), tt(nc, nr), pitch, s
        real(kind=8), intent(out) :: best
        integer(kind=8), intent(out) :: kbest, nsel
        integer(kind=8), intent(out) :: isel(kmax)
        real(kind=8), intent(out) :: psel(m)
        real(kind=8), allocatable :: fp(:), sufmax(:), gst(:, :), gpos(:)
        integer(kind=8), allocatable :: nxt(:), chain(:), itmp(:)
        integer(kind=8) :: j, i, kk
        real(kind=8) :: tol
!
        allocate (fp(nr), sufmax(nr+1), gst(nc, 0:m), gpos(nc), nxt(nr), chain(m), itmp(kmax))
        best = 0.d0
        kbest = 0
        nsel = 0
        isel(:) = 0
        psel(:) = 0.d0
        if (nr .lt. 1 .or. nc .lt. 1) goto 99
! - favourable bound of one vehicle, its suffix maximum, next reference
        do j = 1, nr
            fp(j) = fplus(tt(1, j))
        end do
        sufmax(nr+1) = 0.d0
        do j = nr, 1, -1
            sufmax(j) = max(sufmax(j+1), fp(j))
        end do
        i = 1
        do j = 1, nr
            tol = 1.d-9*max(1.d0, abs(rc(j)))
            if (i .lt. j+1) i = j+1
            do while (i .le. nr)
                if (rc(i) .ge. rc(j)+pitch-tol) exit
                i = i+1
            end do
            nxt(j) = i
        end do
        gst(:, 0) = 0.d0
        call explore(0_8, 0_8)
99      continue
        best = s*best
        deallocate (fp, sufmax, gst, gpos, nxt, chain, itmp)
!
    contains
!
        function fplus(f) result(b)
            real(kind=8), intent(in) :: f(nc)
            real(kind=8) :: b
            integer(kind=8) :: kq
            gpos(:) = s*max(s*f(:), 0.d0)
            call file_set_extremes(nc, yc, gpos, w, kmax, coef, s, b, kq, itmp)
            b = s*b
        end function fplus
!
        recursive subroutine explore(depth, jlast)
            integer(kind=8), intent(in) :: depth, jlast
            integer(kind=8) :: jj, j0, kq
            real(kind=8) :: fg, bnd, val
            j0 = 1
            if (depth .gt. 0) j0 = nxt(jlast)
            fg = 0.d0
            if (depth .gt. 0) fg = fplus(gst(1, depth))
            do jj = j0, nr
! ------------- a vehicle without unfavourable effect adds nothing
                if (fp(jj) .le. 0.d0) cycle
                bnd = fg+fp(jj)
                if (nxt(jj) .le. nr) bnd = bnd+dble(m-depth-1)*sufmax(nxt(jj))
                if (bnd .le. best) cycle
                gst(:, depth+1) = gst(:, depth)+tt(:, jj)
                chain(depth+1) = jj
                call file_set_extremes(nc, yc, gst(1, depth+1), w, kmax, coef, s, val, kq, itmp)
                val = s*val
                if (val .gt. best) then
                    best = val
                    kbest = kq
                    isel(:) = 0
                    isel(1:kq) = itmp(1:kq)
                    nsel = depth+1
                    do kk = 1, nsel
                        psel(kk) = rc(chain(kk))
                    end do
                end if
                if (depth+1 .lt. m .and. nxt(jj) .le. nr) call explore(depth+1, jj)
            end do
        end subroutine explore
!
    end subroutine front_extremes
!
! --------------------------------------------------------------------------------------------------
! Integral of the part of sign s (+1 / -1) of the bilinear surface eta (nx, ny,
! row index along x) over the rectangle [xlo, xhi] x [ylo, yhi]. Each cell is
! cut by the rectangle; a bilinear function reaching its extremes at the
! corners of a rectangle, the piece has a uniform sign when its four corners
! have, and its integral is then exact (area times the mean of the corners).
! A piece crossed by the zero line is split into two linear triangles along
! each diagonal, clipped exactly by the zero line (straight on a triangle),
! and the two splittings are averaged.
!
    function surf_sign_integral(nx, ny, gx, gy, eta, s, xlo, xhi, ylo, yhi) result(v)
        integer(kind=8), intent(in) :: nx, ny
        real(kind=8), intent(in) :: gx(nx), gy(ny), eta(nx, ny), s, xlo, xhi, ylo, yhi
        real(kind=8) :: v
        integer(kind=8) :: i, j, k
        real(kind=8) :: p(3, 4), xa, xb, ya, yb, u, w, c(4), sc
        v = 0.d0
        do j = 1, ny-1
            ya = max(gy(j), ylo)
            yb = min(gy(j+1), yhi)
            if (yb .le. ya) cycle
            do i = 1, nx-1
                xa = max(gx(i), xlo)
                xb = min(gx(i+1), xhi)
                if (xb .le. xa) cycle
                p(1:2, 1) = (/xa, ya/)
                p(1:2, 2) = (/xb, ya/)
                p(1:2, 3) = (/xb, yb/)
                p(1:2, 4) = (/xa, yb/)
                do k = 1, 4
                    u = (p(1, k)-gx(i))/(gx(i+1)-gx(i))
                    w = (p(2, k)-gy(j))/(gy(j+1)-gy(j))
                    p(3, k) = (1.d0-u)*(1.d0-w)*eta(i, j)+u*(1.d0-w)*eta(i+1, j)+ &
                              u*w*eta(i+1, j+1)+(1.d0-u)*w*eta(i, j+1)
                    c(k) = s*p(3, k)
                end do
                if (all(c .ge. 0.d0)) then
                    v = v+(xb-xa)*(yb-ya)*0.25d0*sum(p(3, 1:4))
                else if (all(c .le. 0.d0)) then
                    cycle
                else
                    sc = 0.5d0*(tri_part(p(:, 1), p(:, 2), p(:, 3))+ &
                                tri_part(p(:, 1), p(:, 3), p(:, 4))+ &
                                tri_part(p(:, 1), p(:, 2), p(:, 4))+ &
                                tri_part(p(:, 2), p(:, 3), p(:, 4)))
                    v = v+sc
                end if
            end do
        end do
!
    contains
!
        function tri_part(p1, p2, p3) result(w)
            real(kind=8), intent(in) :: p1(3), p2(3), p3(3)
            real(kind=8) :: w
            real(kind=8) :: q(3, 16), r(3, 16)
            integer(kind=8) :: nq, nr, k
            nq = 3
            q(:, 1) = p1
            q(:, 2) = p2
            q(:, 3) = p3
            call clip(nq, q, nr, r, (/0.d0, 0.d0, s/), 0.d0)
            w = 0.d0
            do k = 2, nr-1
                w = w+0.5d0*abs((r(1, k)-r(1, 1))*(r(2, k+1)-r(2, 1))- &
                                (r(1, k+1)-r(1, 1))*(r(2, k)-r(2, 1)))* &
                    (r(3, 1)+r(3, k)+r(3, k+1))/3.d0
            end do
        end function tri_part
!
    end function surf_sign_integral
!
! --------------------------------------------------------------------------------------------------
! Nodal forces of the uniform load q on the part of sign s of eta over the
! rectangle, consistent with surf_sign_integral: f(i, j) receives q times the
! integral of the shape function of the grid node (i, j) over the region that
! surf_sign_integral integrates, so that sum f(i, j) eta(i, j) = q times its
! value. Pieces of uniform sign: products of the 1D integrals of the hat
! functions (bilinear shape functions). Crossed pieces: on each clipped
! triangle the linear interpolant of the corners is integrated; the
! barycentric weights of the corners go to the cell nodes through the
! bilinear shape functions at the corners.
!
    subroutine surf_sign_detail(nx, ny, gx, gy, eta, s, xlo, xhi, ylo, yhi, q, f)
        integer(kind=8), intent(in) :: nx, ny
        real(kind=8), intent(in) :: gx(nx), gy(ny), eta(nx, ny), s, xlo, xhi, ylo, yhi, q
        real(kind=8), intent(inout) :: f(nx, ny)
        integer(kind=8) :: i, j, k
        real(kind=8) :: p(3, 4), xa, xb, ya, yb, u(4), w(4), c(4), hx, hy, ax(2), ay(2)
        real(kind=8) :: wc(4)
        do j = 1, ny-1
            ya = max(gy(j), ylo)
            yb = min(gy(j+1), yhi)
            if (yb .le. ya) cycle
            hy = gy(j+1)-gy(j)
            do i = 1, nx-1
                xa = max(gx(i), xlo)
                xb = min(gx(i+1), xhi)
                if (xb .le. xa) cycle
                hx = gx(i+1)-gx(i)
                p(1:2, 1) = (/xa, ya/)
                p(1:2, 2) = (/xb, ya/)
                p(1:2, 3) = (/xb, yb/)
                p(1:2, 4) = (/xa, yb/)
                do k = 1, 4
                    u(k) = (p(1, k)-gx(i))/hx
                    w(k) = (p(2, k)-gy(j))/hy
                    p(3, k) = (1.d0-u(k))*(1.d0-w(k))*eta(i, j)+u(k)*(1.d0-w(k))*eta(i+1, j)+ &
                              u(k)*w(k)*eta(i+1, j+1)+(1.d0-u(k))*w(k)*eta(i, j+1)
                    c(k) = s*p(3, k)
                end do
                if (all(c .ge. 0.d0)) then
! ----------------- integrals of the hat functions over [xa, xb] and [ya, yb]
                    ax(1) = ((gx(i+1)-xa)**2-(gx(i+1)-xb)**2)/(2.d0*hx)
                    ax(2) = ((xb-gx(i))**2-(xa-gx(i))**2)/(2.d0*hx)
                    ay(1) = ((gy(j+1)-ya)**2-(gy(j+1)-yb)**2)/(2.d0*hy)
                    ay(2) = ((yb-gy(j))**2-(ya-gy(j))**2)/(2.d0*hy)
                    f(i, j) = f(i, j)+q*ax(1)*ay(1)
                    f(i+1, j) = f(i+1, j)+q*ax(2)*ay(1)
                    f(i+1, j+1) = f(i+1, j+1)+q*ax(2)*ay(2)
                    f(i, j+1) = f(i, j+1)+q*ax(1)*ay(2)
                else if (all(c .le. 0.d0)) then
                    cycle
                else
! ----------------- weights of the piece corners, then to the cell nodes
                    wc(:) = 0.d0
                    call tri_weights(1_8, 2_8, 3_8)
                    call tri_weights(1_8, 3_8, 4_8)
                    call tri_weights(1_8, 2_8, 4_8)
                    call tri_weights(2_8, 3_8, 4_8)
                    do k = 1, 4
                        f(i, j) = f(i, j)+0.5d0*q*wc(k)*(1.d0-u(k))*(1.d0-w(k))
                        f(i+1, j) = f(i+1, j)+0.5d0*q*wc(k)*u(k)*(1.d0-w(k))
                        f(i+1, j+1) = f(i+1, j+1)+0.5d0*q*wc(k)*u(k)*w(k)
                        f(i, j+1) = f(i, j+1)+0.5d0*q*wc(k)*(1.d0-u(k))*w(k)
                    end do
                end if
            end do
        end do
!
    contains
!
! - integrals of the barycentric coordinates of the corners k1, k2, k3 over
!   the part of sign s of the triangle (linear interpolant), added to wc
        subroutine tri_weights(k1, k2, k3)
            integer(kind=8), intent(in) :: k1, k2, k3
            real(kind=8) :: qq(3, 16), r(3, 16), dt, ar, lam(3, 16)
            integer(kind=8) :: nq, nr, m, kk(3), l
            kk = (/k1, k2, k3/)
            nq = 3
            do l = 1, 3
                qq(:, l) = p(:, kk(l))
            end do
            call clip(nq, qq, nr, r, (/0.d0, 0.d0, s/), 0.d0)
            if (nr .lt. 3) return
            dt = (p(1, k2)-p(1, k1))*(p(2, k3)-p(2, k1))-(p(1, k3)-p(1, k1))*(p(2, k2)-p(2, k1))
            if (dt .eq. 0.d0) return
            do m = 1, nr
                lam(2, m) = ((r(1, m)-p(1, k1))*(p(2, k3)-p(2, k1))- &
                             (p(1, k3)-p(1, k1))*(r(2, m)-p(2, k1)))/dt
                lam(3, m) = ((p(1, k2)-p(1, k1))*(r(2, m)-p(2, k1))- &
                             (r(1, m)-p(1, k1))*(p(2, k2)-p(2, k1)))/dt
                lam(1, m) = 1.d0-lam(2, m)-lam(3, m)
            end do
            do m = 2, nr-1
                ar = 0.5d0*abs((r(1, m)-r(1, 1))*(r(2, m+1)-r(2, 1))- &
                               (r(1, m+1)-r(1, 1))*(r(2, m)-r(2, 1)))
                do l = 1, 3
                    wc(kk(l)) = wc(kk(l))+ar*(lam(l, 1)+lam(l, m)+lam(l, m+1))/3.d0
                end do
            end do
        end subroutine tri_weights
!
    end subroutine surf_sign_detail
!
! --------------------------------------------------------------------------------------------------
! Sutherland-Hodgman clip of the polygon q (points (x, y, value)) by the
! half-space c . p + e >= 0, linear interpolation of the three coordinates
!
    subroutine clip(nq, q, nr, r, c, e)
        integer(kind=8), intent(in) :: nq
        real(kind=8), intent(in) :: q(3, 16), c(3), e
        integer(kind=8), intent(out) :: nr
        real(kind=8), intent(out) :: r(3, 16)
        integer(kind=8) :: k, kn
        real(kind=8) :: fa, fb
        nr = 0
        if (nq .lt. 1) return
        do k = 1, nq
            kn = mod(k, nq)+1
            fa = dot_product(c, q(:, k))+e
            fb = dot_product(c, q(:, kn))+e
            if (fa .ge. 0.d0) then
                nr = nr+1
                r(:, nr) = q(:, k)
            end if
            if ((fa .ge. 0.d0 .and. fb .lt. 0.d0) .or. (fa .lt. 0.d0 .and. fb .ge. 0.d0)) then
                nr = nr+1
                r(:, nr) = q(:, k)+(fa/(fa-fb))*(q(:, kn)-q(:, k))
            end if
        end do
    end subroutine clip
!
! --------------------------------------------------------------------------------------------------
! In-place ascending sort and removal of duplicates (relative tolerance 1e-12);
! nv is updated to the number of distinct values
!
    subroutine sort_unique(nv, v)
        integer(kind=8), intent(inout) :: nv
        real(kind=8), intent(inout) :: v(*)
        integer(kind=8) :: i, last, nu
        real(kind=8) :: t
        if (nv .lt. 1) return
        do i = nv/2, 1, -1
            call sift(v, i, nv)
        end do
        do last = nv, 2, -1
            t = v(1)
            v(1) = v(last)
            v(last) = t
            call sift(v, 1_8, last-1)
        end do
        nu = 1
        do i = 2, nv
            if (v(i)-v(nu) .gt. 1.d-12*max(1.d0, abs(v(i)))) then
                nu = nu+1
                v(nu) = v(i)
            end if
        end do
        nv = nu
    end subroutine sort_unique
!
    subroutine sift(v, start, last)
        real(kind=8), intent(inout) :: v(*)
        integer(kind=8), intent(in) :: start, last
        integer(kind=8) :: root, child
        real(kind=8) :: t
        root = start
        do while (2*root .le. last)
            child = 2*root
            if (child+1 .le. last) then
                if (v(child+1) .gt. v(child)) child = child+1
            end if
            if (v(root) .lt. v(child)) then
                t = v(root)
                v(root) = v(child)
                v(child) = t
                root = child
            else
                return
            end if
        end do
    end subroutine sift
!
end module trafic_module
