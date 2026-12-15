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

subroutine op0012()
    use barre_aster_module
    implicit none
! ----------------------------------------------------------------------
!
!     OPERATEUR CALC_LIAISON_BARRE
!
!     Kinematic relations tying the detached end of a beam cell (new node S
!     made by CREA_MAILLAGE / EXTR_BARRE) to the original node M:
!       - rigid end offset e = x_S - x_M (EXCENTREMENT, global axes):
!         u_S = u_M + theta_M x e, theta_S = theta_M (linearised rigid arm);
!       - end releases (DDL_LIBRE, local axes of the cell): the relations
!         are written for the retained local components only,
!           P_k . (u_S - u_M - theta_M x e) = 0   (k = DX, DY, DZ retained)
!           P_k . (theta_S - theta_M) = 0         (k = DRX, DRY, DRZ retained)
!         with P_k the k-th local axis (row k of the matrix pgl).
!     The master node M is the node of GROUP_NO at x_S - e. Result: a table
!     of the terms of the relations (AFFE_CHAR_LIAISON_BARRE applies them
!     as LIAISON_DDL).
!
! ----------------------------------------------------------------------
#include "jeveux.h"
#include "asterc/getfac.h"
#include "asterc/getres.h"
#include "asterfort/dismoi.h"
#include "asterfort/getvid.h"
#include "asterfort/getvr8.h"
#include "asterfort/getvtx.h"
#include "asterfort/infmaj.h"
#include "asterfort/infniv.h"
#include "asterfort/int_to_char8.h"
#include "asterfort/jeexin.h"
#include "asterfort/jelira.h"
#include "asterfort/jeveuo.h"
#include "asterfort/jexnom.h"
#include "asterfort/jexnum.h"
#include "asterfort/tbajli.h"
#include "asterfort/tbajpa.h"
#include "asterfort/tbcrsd.h"
#include "asterfort/utmess.h"
!
    integer(kind=8), parameter :: nbpara = 4
    character(len=16), parameter :: nompar(nbpara) = (/ &
                                    'NUME_RELATION   ', 'NUME_NOEUD      ', &
                                    'DDL             ', 'COEF            '/)
    character(len=3), parameter :: typpar(nbpara) = (/'I  ', 'I  ', 'K8 ', 'R  '/)
    character(len=8), parameter :: ddlnam(6) = (/'DX      ', 'DY      ', 'DZ      ', &
                                                 'DRX     ', 'DRY     ', 'DRZ     '/)
!
    character(len=8) :: resu, model, carael, mesh, libre(6), kv(2)
    character(len=16) :: concep, k16bid
    character(len=24) :: grma, grno
    integer(kind=8) :: ifm, niv, nbret, nocc, iocc, ic, k, kk, m, j, nfound, imast, nrel
    integer(kind=8) :: nlib, iret, numa, slave, ntot
    integer(kind=8) :: vint(2)
    real(kind=8) :: ecc(3), prec, xl, d, p(3, 3), coef(9), cmax, vreal(1)
    integer(kind=8) :: node(9), idof(9)
    complex(kind=8) :: vc(1)
    character(len=8) :: vk(1)
    aster_logical :: keep(6)
    real(kind=8), allocatable :: pg(:, :, :)
    integer(kind=8), pointer :: gma(:) => null(), gno(:) => null(), cnx(:) => null()
    real(kind=8), pointer :: coor(:) => null()
!
    call infmaj()
    call infniv(ifm, niv)
    call getres(resu, concep, k16bid)
    call getvid(' ', 'MODELE', scal=model, nbret=nbret)
    call getvid(' ', 'CARA_ELEM', scal=carael, nbret=nbret)
    call getvr8(' ', 'PRECISION', scal=prec, nbret=nbret)
    call dismoi('NOM_MAILLA', model, 'MODELE', repk=mesh)
    call jeveuo(mesh//'.COORDO    .VALE', 'L', vr=coor)
    call tbcrsd(resu, 'G')
    call tbajpa(resu, nbpara, nompar, typpar)
    nrel = 0
    ntot = 0
!
    call getfac('EXTR_BARRE', nocc)
    do iocc = 1, nocc
        call getvtx('EXTR_BARRE', 'GROUP_MA', iocc=iocc, scal=grma, nbret=nbret)
        call getvtx('EXTR_BARRE', 'GROUP_NO', iocc=iocc, scal=grno, nbret=nbret)
        ecc = 0.d0
        call getvr8('EXTR_BARRE', 'EXCENTREMENT', iocc=iocc, nbval=3, vect=ecc, nbret=nbret)
        call getvtx('EXTR_BARRE', 'DDL_LIBRE', iocc=iocc, nbval=6, vect=libre, nbret=nlib)
        do k = 1, 6
            keep(k) = .true.
            do j = 1, max(nlib, 0_8)
                if (libre(j) .eq. ddlnam(k)) keep(k) = .false.
            end do
        end do
        call jeexin(jexnom(mesh//'.GROUPEMA', grma), iret)
        if (iret .eq. 0) call utmess('F', 'BARRE_11', sk=grma)
        call jeexin(jexnom(mesh//'.GROUPENO', grno), iret)
        if (iret .eq. 0) call utmess('F', 'BARRE_22', sk=grno)
        call jeveuo(jexnom(mesh//'.GROUPEMA', grma), 'L', vi=gma)
        call jeveuo(jexnom(mesh//'.GROUPENO', grno), 'L', vi=gno)
        if (allocated(pg)) deallocate (pg)
        allocate (pg(3, 3, size(gma)))
        call bar_elem_pgl(carael, size(gma, kind=8), gma, pg)
        do ic = 1, size(gma)
            numa = gma(ic)
            call jelira(jexnum(mesh//'.CONNEX', numa), 'LONMAX', m)
            if (m .ne. 2) call utmess('F', 'BARRE_23', sk=int_to_char8(numa))
            call jeveuo(jexnum(mesh//'.CONNEX', numa), 'L', vi=cnx)
            xl = sqrt(sum((coor(3*cnx(2)-2:3*cnx(2))-coor(3*cnx(1)-2:3*cnx(1)))**2))
            p = pg(:, :, ic)
            do kk = 1, 2
                slave = cnx(kk)
                kv(1) = int_to_char8(numa)
                kv(2) = int_to_char8(slave)
                if (findloc(gno, slave, 1) .gt. 0) call utmess('F', 'BARRE_26', nk=2, valk=kv)
                nfound = 0
                imast = 0
                do j = 1, size(gno)
                    d = sqrt(sum((coor(3*gno(j)-2:3*gno(j))+ecc-coor(3*slave-2:3*slave))**2))
                    if (d .le. prec*xl) then
                        nfound = nfound+1
                        imast = gno(j)
                    end if
                end do
                if (nfound .gt. 1) call utmess('F', 'BARRE_27', nk=2, valk=kv)
                if (nfound .eq. 0) cycle
                ntot = ntot+1
                do k = 1, 6
                    if (.not. keep(k)) cycle
                    m = 0
                    if (k .le. 3) then
                        do j = 1, 3
                            call term(slave, j, p(k, j))
                            call term(imast, j, -p(k, j))
                        end do
                        call term(imast, 4_8, p(k, 2)*ecc(3)-p(k, 3)*ecc(2))
                        call term(imast, 5_8, -p(k, 1)*ecc(3)+p(k, 3)*ecc(1))
                        call term(imast, 6_8, p(k, 1)*ecc(2)-p(k, 2)*ecc(1))
                    else
                        do j = 1, 3
                            call term(slave, j+3, p(k-3, j))
                            call term(imast, j+3, -p(k-3, j))
                        end do
                    end if
                    cmax = maxval(abs(coef(1:m)))
                    nrel = nrel+1
                    do j = 1, m
                        if (abs(coef(j)) .le. 1.d-14*cmax) cycle
                        vint(1) = nrel
                        vint(2) = node(j)
                        vk(1) = ddlnam(idof(j))
                        vreal(1) = coef(j)
                        call tbajli(resu, nbpara, nompar, vint, vreal, vc, vk, 0_8)
                    end do
                end do
            end do
        end do
    end do
    if (ntot .eq. 0) call utmess('F', 'BARRE_28')
    if (niv .ge. 2) write (ifm, '(A,2I8)') 'CALC_LIAISON_BARRE ends, relations ', ntot, nrel
!
contains
!
    subroutine term(no, dof, c)
        integer(kind=8), intent(in) :: no, dof
        real(kind=8), intent(in) :: c
        m = m+1
        node(m) = no
        idof(m) = dof
        coef(m) = c
    end subroutine term
!
end subroutine op0012
