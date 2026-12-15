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

subroutine projpo(tablca, lirela, nmabet, nbmabe, mesh, icabl, nbnoca, xnoca, ynoca, znoca, &
                  model, chmat, carael)
    use poutre_courbe_module, only: pco_elem, pco_point, pco_project, pco_rigi, pco_shape
    use pco_aster_module, only: pco_cells
    implicit none
#include "asterf_types.h"
#include "jeveux.h"
#include "asterfort/afrela.h"
#include "asterfort/int_to_char8.h"
#include "asterfort/jedema.h"
#include "asterfort/jeexin.h"
#include "asterfort/jemarq.h"
#include "asterfort/jenonu.h"
#include "asterfort/jeveuo.h"
#include "asterfort/jexnom.h"
#include "asterfort/jexnum.h"
#include "asterfort/tbajli.h"
#include "asterfort/utmess.h"
    character(len=19), intent(in) :: tablca, lirela, xnoca, ynoca, znoca
    character(len=24), intent(in) :: nmabet
    character(len=8), intent(in) :: mesh
    integer(kind=8), intent(in) :: nbmabe, icabl, nbnoca(*)
    character(len=8), intent(in) :: model, chmat, carael
! ----------------------------------------------------------------------
!
!     DEFI_CABLE_BP, concrete represented by beam elements (SEG2 cells
!     of POU_D_*): each node P of the cable is tied to the beam cell whose
!     axis is the closest, projected at the point X(xi) = X1 + xi (X2 - X1)
!     (0 <= xi <= 1), by a rigid arm e = P - X(xi) on the translations and
!     rotations of the cell interpolated linearly:
!       u_P = sum_n N_n (u_n + theta_n x e),  N_1 = 1 - xi, N_2 = xi
!     three relations per node (DX, DY, DZ). When P is in front of a node
!     of the beam (xi = 0 or 1), the arm is that of the node alone and the
!     relation is exact for any beam element.
!
!     Curved beams (SEG3 cells of POU_COURBE, the arc through the three
!     nodes): P is projected at the closest point X(s) of the arc and tied to
!     the section at s by the arm e = P - X(s), the displacement and the
!     rotation of the section being those of the exact static shape
!     functions N(s) of the element (the unloaded element, te0059):
!       u_P = [I, -skew(e)] N(s) d,  d the 12 translations and rotations
!     of the end nodes. The prestress force at P is then carried to the
!     nodes by N(s)^T: its equivalent nodal forces are exact for the element
!     (Betti), whatever the position of P along the arc.
!
!     The rows of the cable in the table are completed as in projca:
!     MAILLE_BETON_VOISINE, NOEUD_BETON_VOISIN, INDICE_PROJECTION (0 inside
!     the cell, 1 in front of a node) and EXCENTRICITE (|e|).
!
! ----------------------------------------------------------------------
    integer(kind=8) :: nbno, nbpara, nblign, ideca, ipara, inoca, i, ima, numa, n1, n2
    integer(kind=8) :: ier, iproj, nterm, k, jcoor, jxca, jyca, jzca, jnoca, ibest, noebe
    real(kind=8) :: p(3), x1(3), x2(3), d(3), e(3), xi, xibest, l2, dist, dbest, xn(2), ebest(3)
    real(kind=8) :: coef(13), direct(3, 13), excent, s, sbest, xq(3), lam(3, 3), k22(6, 6)
    real(kind=8) :: g(12, 6), kel(12, 12), nm(6, 12), rows(3, 12), cmax
    integer(kind=8) :: dimens(13), nodes(2), nseg3, ityp, ic, j, iel(nbmabe)
    character(len=8) :: nomddl(13), nomnoe(13), nnoeca, voisin(2), k8b
    aster_logical :: inside, lseg3
    type(pco_elem), allocatable :: els(:)
    integer(kind=8), pointer :: typmail(:) => null()
    character(len=24) :: nonoca
    complex(kind=8) :: cbid
    aster_logical :: lcolleNd, lcolleEl
    integer(kind=8), pointer :: tbnp(:) => null(), mabet(:) => null(), cnx(:) => null()
    character(len=24), pointer :: tblp(:) => null()
    real(kind=8), parameter :: tol = 1.d-6
    character(len=24), parameter :: param(4) = (/'MAILLE_BETON_VOISINE    ', &
                                                 'NOEUD_BETON_VOISIN      ', &
                                                 'INDICE_PROJECTION       ', &
                                                 'EXCENTRICITE            '/)
    character(len=2), parameter :: ctra(3) = (/'DX', 'DY', 'DZ'/)
    character(len=3), parameter :: crot(3) = (/'DRX', 'DRY', 'DRZ'/)
!
    call jemarq()
    cbid = (0.d0, 0.d0)
    direct = 0.d0
    dimens = 0
    k8b = ' '
    call jeexin(mesh//'.NOMNOE', ier)
    lcolleNd = ier .ne. 0
    call jeexin(mesh//'.NOMAMI', ier)
    lcolleEl = ier .ne. 0
    call jeveuo(mesh//'.COORDO    .VALE', 'L', jcoor)
    call jeveuo(nmabet, 'L', vi=mabet)
!   curved beam cells (SEG3): element data
    call jeveuo(mesh//'.TYPMAIL', 'L', vi=typmail)
    call jenonu(jexnom('&CATA.TM.NOMTM', 'SEG3'), ityp)
    nseg3 = 0
    iel = 0
    do i = 1, nbmabe
        if (typmail(mabet(i)) .eq. ityp) then
            nseg3 = nseg3+1
            iel(i) = nseg3
        end if
    end do
    allocate (els(max(nseg3, 1_8)))
    if (nseg3 .gt. 0) call pco_cells(model, carael, chmat, nseg3, pack(mabet(1:nbmabe), &
                                                                       iel .gt. 0), els)
!
    nbno = nbnoca(icabl)
    call jeveuo(tablca//'.TBNP', 'L', vi=tbnp)
    nbpara = tbnp(1)
    nblign = tbnp(2)
    ideca = nblign-nbno
    call jeveuo(tablca//'.TBLP', 'L', vk24=tblp)
    do ipara = 1, nbpara
        if (tblp(1+4*(ipara-1)) .eq. 'NOEUD_CABLE') then
            nonoca = tblp(1+4*(ipara-1)+2)
            call jeveuo(nonoca, 'L', jnoca)
        end if
    end do
    call jeveuo(xnoca, 'L', jxca)
    call jeveuo(ynoca, 'L', jyca)
    call jeveuo(znoca, 'L', jzca)
!
    do inoca = 1, nbno
        nnoeca = zk8(jnoca+ideca+inoca-1)
        p(1) = zr(jxca+ideca+inoca-1)
        p(2) = zr(jyca+ideca+inoca-1)
        p(3) = zr(jzca+ideca+inoca-1)
! closest beam axis
        ibest = 0
        dbest = 0.d0
        xibest = 0.d0
        ic = 0
        do i = 1, nbmabe
            ima = mabet(i)
            call jeveuo(jexnum(mesh//'.CONNEX', ima), 'L', vi=cnx)
            if (iel(i) .gt. 0) then
!               arc of a curved beam: closest point X(s)
                call pco_project(els(iel(i)), p, tol, s, inside)
                if (.not. inside) cycle
                call pco_point(els(iel(i)), s, xq, lam)
                e = p-xq
                dist = sqrt(dot_product(e, e))
                if (ibest .eq. 0 .or. dist .lt. dbest*(1.d0-tol)) then
                    ibest = ima
                    dbest = dist
                    xibest = s/els(iel(i))%leng
                    sbest = s
                    ebest = e
                    nodes = cnx(1:2)
                    ic = iel(i)
                end if
                cycle
            end if
            x1 = zr(jcoor+3*(cnx(1)-1):jcoor+3*(cnx(1)-1)+2)
            x2 = zr(jcoor+3*(cnx(2)-1):jcoor+3*(cnx(2)-1)+2)
            d = x2-x1
            l2 = dot_product(d, d)
            if (l2 .le. 0.d0) cycle
            xi = dot_product(p-x1, d)/l2
            if (xi .lt. -tol .or. xi .gt. 1.d0+tol) cycle
            xi = min(max(xi, 0.d0), 1.d0)
            e = p-(x1+xi*d)
            dist = sqrt(dot_product(e, e))
            if (ibest .eq. 0 .or. dist .lt. dbest*(1.d0-tol)) then
                ibest = ima
                dbest = dist
                xibest = xi
                ebest = e
                nodes = cnx(1:2)
                ic = 0
            end if
        end do
        if (ibest .eq. 0) call utmess('F', 'MODELISA5_82', si=icabl, sk=nnoeca)
!
! shape functions, a node in front of P alone
        xn(1) = 1.d0-xibest
        xn(2) = xibest
        iproj = 0
        if (xibest .le. tol) then
            xn = (/1.d0, 0.d0/)
            iproj = 1
        else if (xibest .ge. 1.d0-tol) then
            xn = (/0.d0, 1.d0/)
            iproj = 1
        end if
        e = ebest
! a cable node shared with the beam needs no relation
        if (iproj .eq. 1) then
            noebe = nodes(1)
            if (xn(2) .gt. 0.5d0) noebe = nodes(2)
            if (int_to_char8(noebe, lcolleNd, mesh, "NOEUD") .eq. nnoeca) cycle
        end if
        lseg3 = ic .gt. 0 .and. iproj .eq. 0
        if (lseg3) then
! curved beam: u_P = [I, -skew(e)] N(s) d
            call pco_rigi(els(ic), k22, g, kel, ier)
            if (ier .ne. 0) call utmess('F', 'POUTRECOURBE_2', &
                                        sk=int_to_char8(ibest, lcolleEl, mesh, "MAILLE"))
            call pco_shape(els(ic), k22, g, sbest, nm)
            do j = 1, 12
                rows(1, j) = nm(1, j)-(e(2)*nm(6, j)-e(3)*nm(5, j))
                rows(2, j) = nm(2, j)-(e(3)*nm(4, j)-e(1)*nm(6, j))
                rows(3, j) = nm(3, j)-(e(1)*nm(5, j)-e(2)*nm(4, j))
            end do
            do k = 1, 3
                nterm = 1
                nomnoe(1) = nnoeca
                nomddl(1) = ctra(k)
                coef(1) = 1.d0
!               coefficients below the rounding of the largest one are dropped
                cmax = maxval(abs(rows(k, :)))
                do j = 1, 12
                    if (abs(rows(k, j)) .le. 1.d-14*cmax) cycle
                    numa = nodes(1+(j-1)/6)
                    if (mod(j-1, 6) .lt. 3) then
                        call add_term(numa, ctra(1+mod(j-1, 6)), -rows(k, j))
                    else
                        call add_term(numa, crot(mod(j-1, 6)-2), -rows(k, j))
                    end if
                end do
                call afrela(coef, [cbid], nomddl, nomnoe, dimens, direct, nterm, 0.d0, cbid, &
                            k8b, 'REEL', 'REEL', 0.d0, lirela)
            end do
        end if
! relations u_P,k - sum_n N_n (u_n,k + (theta_n x e)_k) = 0
        do k = 1, 3
            if (lseg3) exit
            nterm = 1
            nomnoe(1) = nnoeca
            nomddl(1) = ctra(k)
            coef(1) = 1.d0
            do i = 1, 2
                if (xn(i) .eq. 0.d0) cycle
                numa = nodes(i)
                n1 = mod(k, 3)+1
                n2 = mod(k+1, 3)+1
! (theta x e)_k = theta_n1 e_n2 - theta_n2 e_n1
                call add_term(numa, ctra(k), -xn(i))
                call add_term(numa, crot(n1), -xn(i)*e(n2))
                call add_term(numa, crot(n2), xn(i)*e(n1))
            end do
            call afrela(coef, [cbid], nomddl, nomnoe, dimens, direct, nterm, 0.d0, cbid, k8b, &
                        'REEL', 'REEL', 0.d0, lirela)
        end do
!
        excent = sqrt(dot_product(e, e))
        noebe = nodes(1)
        if (xibest .gt. 0.5d0) noebe = nodes(2)
        voisin(1) = int_to_char8(ibest, lcolleEl, mesh, "MAILLE")
        voisin(2) = int_to_char8(noebe, lcolleNd, mesh, "NOEUD")
        call tbajli(tablca, 4, param, [iproj], [excent], [cbid], voisin, ideca+inoca)
    end do
!
    deallocate (els)
    call jedema()
!
contains
!
    subroutine add_term(node, ddl, c)
        integer(kind=8), intent(in) :: node
        character(len=*), intent(in) :: ddl
        real(kind=8), intent(in) :: c
        if (c .eq. 0.d0) return
        nterm = nterm+1
        nomnoe(nterm) = int_to_char8(node, lcolleNd, mesh, "NOEUD")
        nomddl(nterm) = ddl
        coef(nterm) = c
    end subroutine add_term
!
end subroutine projpo
