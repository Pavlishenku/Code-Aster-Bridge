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

module barre_aster_module
! ----------------------------------------------------------------------
!
!     Data of the beam elements POU_D_E / POU_D_T of a model for
!     barre_module: nodes, length, local axes (CARA_ELEM orientation,
!     global -> local matrix pgl as matrot), section (CARA_ELEM, constant
!     section only) and elastic material (CHAM_MATER, ELAS E and NU);
!     ordered paths of beam elements; the table of span loads written by
!     CALC_CHAR_BARRE and CALC_PRECONT_BARRE (local rows PONCT and
!     REPARTIE, equivalent nodal loads NODALE); the loads applied inside
!     the elements by the analysis itself (FORCE_POUTRE, PESANTEUR,
!     thermal expansion), read from the result.
!
! ----------------------------------------------------------------------
    use barre_module
    use listLoad_module, only: getNbLoadsFromList
    use poutre_courbe_module, only: pco_elem, pco_init, pco_load, pco_rigi, pco_loadvec, &
                                    pco_add_point, pco_add_seg, pco_point
    use pco_aster_module, only: pco_cells, pco_curved
    implicit none
    private
#include "jeveux.h"
#include "asterfort/carces.h"
#include "asterfort/cesexi.h"
#include "asterfort/detrsd.h"
#include "asterfort/dismoi.h"
#include "asterfort/exisd.h"
#include "asterfort/jenuno.h"
#include "asterfort/jeveuo.h"
#include "asterfort/jexnum.h"
#include "asterfort/matrot.h"
#include "asterfort/rcvale.h"
#include "asterfort/utmess.h"
#include "asterfort/int_to_char8.h"
#include "asterc/r8prem.h"
#include "asterfort/infniv.h"
#include "asterfort/jeexin.h"
#include "asterfort/jelira.h"
#include "asterfort/jexnom.h"
#include "asterfort/tbajli.h"
#include "asterfort/tbajpa.h"
#include "asterfort/tbcrsd.h"
#include "asterfort/celces.h"
#include "asterfort/fointe.h"
#include "asterfort/rs_get_listload.h"
#include "asterfort/rsadpa.h"
#include "asterfort/rsexpa.h"
#include "asterfort/vrcins.h"
#include "asterfort/vrcref.h"
    public :: bar_elem_data, bar_elem_pgl, bar_path, bar_load_table, bar_table_rows
    public :: bar_traffic_rows
    public :: bar_path_axes
    public :: bar_analysis_loads
    public :: bar_path_geo, bar_path_geom, bar_path_at
!
! Geometry of a path (bar_path_geom): segments, their cells, orientation
! against the path, arc lengths, local axes of the straight cells (pgl) and
! signs of the axes of the path (bar_path_axes), nodes, curved POU_COURBE
! cells (els: geometry and section).
    type bar_path_geo
        integer(kind=8) :: ns = 0
        integer(kind=8), allocatable :: pno(:), pcel(:)
        aster_logical, allocatable :: prev(:), lcur(:)
        real(kind=8), allocatable :: pabs(:), sy(:), sz(:), pgl(:, :, :), xn(:, :)
        type(pco_elem), allocatable :: els(:)
    end type bar_path_geo
!
contains
!
! For the cells cells(1:nc) of the mesh: end nodes, section, pgl.
    subroutine bar_elem_data(model, carael, chmat, nc, cells, nodes, secs, pgl, span)
        character(len=8), intent(in) :: model, carael, chmat
        integer(kind=8), intent(in) :: nc, cells(nc)
        integer(kind=8), intent(out) :: nodes(2, nc)
        type(bar_section), intent(out) :: secs(nc)
        real(kind=8), intent(out) :: pgl(3, 3, nc)
! span: sections of the general span solution accepted, variable sections
! (VARI_SECT), shear centre offsets (EY, EZ) and the element POU_D_TGV
! (warping stiffness E JG, constant section); default: refused
        aster_logical, intent(in), optional :: span
!
        integer(kind=8), parameter :: ncar = 18
        character(len=8), parameter :: ncarac(ncar) = (/'A1      ', 'IY1     ', 'IZ1     ', &
                                                        'AY1     ', 'AZ1     ', 'EY1     ', &
                                                        'EZ1     ', 'JX1     ', 'TVAR    ', &
                                                        'A2      ', 'IY2     ', 'IZ2     ', &
                                                        'AY2     ', 'AZ2     ', 'EY2     ', &
                                                        'EZ2     ', 'JX2     ', 'JG1     '/)
        character(len=8), parameter :: nori(3) = (/'ALPHA   ', 'BETA    ', 'GAMMA   '/)
        character(len=19) :: ligrel, cesc, ceso, cesm
        character(len=8) :: mesh, nomte8, nommat, k8b, nomma
        character(len=16) :: nomte, nomres(2)
        integer(kind=8) :: ic, numa, k, iad, iret, jcd, jcl, jod, jol, jmd, jml, icm(ncar), ico(3)
        integer(kind=8) :: icodre(2)
        real(kind=8) :: car(ncar), ang(3), valres(2), xl, g, dx(3), vopt(1)
        aster_logical :: lvar
        integer(kind=8), pointer :: tyfe(:) => null(), cnx(:) => null()
        real(kind=8), pointer :: coor(:) => null(), vcar(:) => null(), vori(:) => null()
        character(len=8), pointer :: ccar(:) => null(), cori(:) => null(), vmat(:) => null()
!
        call dismoi('NOM_LIGREL', model, 'MODELE', repk=ligrel)
        call dismoi('NOM_MAILLA', model, 'MODELE', repk=mesh)
        call jeveuo(ligrel//'.TYFE', 'L', vi=tyfe)
        call jeveuo(mesh//'.COORDO    .VALE', 'L', vr=coor)
!
        cesc = '&&BARRE.CARGENPO'
        ceso = '&&BARRE.CARORIEN'
        cesm = '&&BARRE.CHAMPMAT'
        call exisd('CARTE', carael//'.CARGENPO', iret)
        if (iret .eq. 0) call utmess('F', 'BARRE_1', sk=carael)
        call carces(carael//'.CARGENPO', 'ELEM', ' ', 'V', cesc, 'A', iret)
        call carces(carael//'.CARORIEN', 'ELEM', ' ', 'V', ceso, 'A', iret)
        call carces(chmat//'.CHAMP_MAT', 'ELEM', ' ', 'V', cesm, 'A', iret)
        call jeveuo(cesc//'.CESD', 'L', jcd)
        call jeveuo(cesc//'.CESL', 'L', jcl)
        call jeveuo(cesc//'.CESC', 'L', vk8=ccar)
        call jeveuo(cesc//'.CESV', 'L', vr=vcar)
        call jeveuo(ceso//'.CESD', 'L', jod)
        call jeveuo(ceso//'.CESL', 'L', jol)
        call jeveuo(ceso//'.CESC', 'L', vk8=cori)
        call jeveuo(ceso//'.CESV', 'L', vr=vori)
        call jeveuo(cesm//'.CESD', 'L', jmd)
        call jeveuo(cesm//'.CESL', 'L', jml)
        call jeveuo(cesm//'.CESV', 'L', vk8=vmat)
        do k = 1, ncar
            icm(k) = 0
            do ic = 1, size(ccar)
                if (ccar(ic) .eq. ncarac(k)) icm(k) = ic
            end do
        end do
        do k = 1, 3
            ico(k) = 0
            do ic = 1, size(cori)
                if (cori(ic) .eq. nori(k)) ico(k) = ic
            end do
        end do
        nomres(1) = 'E'
        nomres(2) = 'NU'
        k8b = ' '
!
        do ic = 1, nc
            numa = cells(ic)
            nomma = int_to_char8(numa)
            nomte = ' '
            if (tyfe(numa) .gt. 0) call jenuno(jexnum('&CATA.TE.NOMTE', tyfe(numa)), nomte)
            lvar = .false.
            if (present(span)) lvar = span
            if (nomte .ne. 'MECA_POU_D_E' .and. nomte .ne. 'MECA_POU_D_T' .and. &
                .not. (lvar .and. nomte .eq. 'MECA_POU_D_TGV')) then
                nomte8 = nomte(1:8)
                call utmess('F', 'BARRE_2', nk=2, valk=(/nomma, nomte8/))
            end if
            call jeveuo(jexnum(mesh//'.CONNEX', numa), 'L', vi=cnx)
            nodes(1, ic) = cnx(1)
            nodes(2, ic) = cnx(2)
            do k = 1, 3
                dx(k) = coor(3*(cnx(2)-1)+k)-coor(3*(cnx(1)-1)+k)
            end do
            xl = sqrt(dx(1)**2+dx(2)**2+dx(3)**2)
! section
            do k = 1, ncar
                car(k) = 0.d0
                if (icm(k) .eq. 0) cycle
                call cesexi('C', jcd, jcl, numa, 1_8, 1_8, icm(k), iad)
                if (iad .gt. 0) car(k) = vcar(iad)
            end do
            if (car(1) .le. 0.d0 .or. car(2) .le. 0.d0 .or. car(3) .le. 0.d0 .or. &
                car(8) .le. 0.d0) call utmess('F', 'BARRE_3', sk=nomma)
            if (nint(car(9)) .ne. 0 .and. .not. lvar) call utmess('F', 'BARRE_4', sk=nomma)
            if (nint(car(9)) .ne. 0 .and. nomte .eq. 'MECA_POU_D_TGV') &
                call utmess('F', 'BARRE_34', sk=nomma)
            if (.not. lvar .and. (car(6) .ne. 0.d0 .or. car(7) .ne. 0.d0 .or. &
                                  car(15) .ne. 0.d0 .or. car(16) .ne. 0.d0)) &
                call utmess('F', 'BARRE_5', sk=nomma)
            if (nint(car(9)) .ne. 0) then
                if (car(10) .le. 0.d0 .or. car(11) .le. 0.d0 .or. car(12) .le. 0.d0 .or. &
                    car(17) .le. 0.d0) call utmess('F', 'BARRE_3', sk=nomma)
            end if
! orientation
            ang = 0.d0
            do k = 1, 3
                if (ico(k) .eq. 0) cycle
                call cesexi('C', jod, jol, numa, 1_8, 1_8, ico(k), iad)
                if (iad .gt. 0) ang(k) = vori(iad)
            end do
            call matrot(ang, pgl(:, :, ic))
! material
            call cesexi('C', jmd, jml, numa, 1_8, 1_8, 1_8, iad)
            if (iad .le. 0) call utmess('F', 'BARRE_6', sk=nomma)
            nommat = vmat(iad)
            call rcvale(nommat, 'ELAS', 0_8, [k8b], [0.d0], 2_8, nomres, valres, icodre, 1_8)
            g = valres(1)/(2.d0*(1.d0+valres(2)))
            call rcvale(nommat, 'ELAS', 0_8, [k8b], [0.d0], 1_8, ['RHO     '], vopt, icodre, 0_8)
            secs(ic)%rho = 0.d0
            if (icodre(1) .eq. 0) secs(ic)%rho = vopt(1)
            call rcvale(nommat, 'ELAS', 0_8, [k8b], [0.d0], 1_8, ['ALPHA   '], vopt, icodre, 0_8)
            secs(ic)%alpha = 0.d0
            if (icodre(1) .eq. 0) secs(ic)%alpha = vopt(1)
            secs(ic)%l = xl
            secs(ic)%ea = valres(1)*car(1)
            secs(ic)%eiy = valres(1)*car(2)
            secs(ic)%eiz = valres(1)*car(3)
            secs(ic)%gj = g*car(8)
            secs(ic)%a = car(1)
            secs(ic)%iy = car(2)
            secs(ic)%iz = car(3)
            secs(ic)%fsy = 0.d0
            secs(ic)%fsz = 0.d0
            if (nomte .eq. 'MECA_POU_D_T' .or. nomte .eq. 'MECA_POU_D_TGV') then
                secs(ic)%fsy = car(4)/(g*car(1))
                secs(ic)%fsz = car(5)/(g*car(1))
            end if
            secs(ic)%eiw = 0.d0
            if (nomte .eq. 'MECA_POU_D_TGV') secs(ic)%eiw = valres(1)*car(18)
! shear centre: EY, EZ of CARA_ELEM are the coordinates of the centroid
! from the shear centre (POST_ELEM CARA_POUTRE stores -ey, -ez, pecapo);
! mean of the end values, as the element stiffness (porigi)
            secs(ic)%ey = -0.5d0*(car(6)+car(15))
            secs(ic)%ez = -0.5d0*(car(7)+car(16))
! variable section: values at node 2
            secs(ic)%tvar = nint(car(9))
            if (secs(ic)%tvar .ne. 0) then
                secs(ic)%ea2 = valres(1)*car(10)
                secs(ic)%eiy2 = valres(1)*car(11)
                secs(ic)%eiz2 = valres(1)*car(12)
                secs(ic)%gj2 = g*car(17)
                secs(ic)%a2 = car(10)
                secs(ic)%iy2 = car(11)
                secs(ic)%iz2 = car(12)
                if (nomte .eq. 'MECA_POU_D_T') then
                    secs(ic)%fsy2 = car(13)/(g*car(10))
                    secs(ic)%fsz2 = car(14)/(g*car(10))
                end if
            end if
        end do
        call detrsd('CHAM_ELEM_S', cesc)
        call detrsd('CHAM_ELEM_S', ceso)
        call detrsd('CHAM_ELEM_S', cesm)
    end subroutine bar_elem_data
!
! Global -> local matrices of the cells cells(1:nc) (CARA_ELEM orientation)
    subroutine bar_elem_pgl(carael, nc, cells, pgl)
        character(len=8), intent(in) :: carael
        integer(kind=8), intent(in) :: nc, cells(nc)
        real(kind=8), intent(out) :: pgl(3, 3, nc)
        character(len=8), parameter :: nori(3) = (/'ALPHA   ', 'BETA    ', 'GAMMA   '/)
        character(len=19) :: ceso
        integer(kind=8) :: ic, k, iad, iret, jod, jol, ico(3)
        real(kind=8) :: ang(3)
        real(kind=8), pointer :: vori(:) => null()
        character(len=8), pointer :: cori(:) => null()
        ceso = '&&BARRE.CARORIEN'
        call exisd('CARTE', carael//'.CARORIEN', iret)
        if (iret .eq. 0) call utmess('F', 'BARRE_1', sk=carael)
        call carces(carael//'.CARORIEN', 'ELEM', ' ', 'V', ceso, 'A', iret)
        call jeveuo(ceso//'.CESD', 'L', jod)
        call jeveuo(ceso//'.CESL', 'L', jol)
        call jeveuo(ceso//'.CESC', 'L', vk8=cori)
        call jeveuo(ceso//'.CESV', 'L', vr=vori)
        do k = 1, 3
            ico(k) = 0
            do ic = 1, size(cori)
                if (cori(ic) .eq. nori(k)) ico(k) = ic
            end do
        end do
        do ic = 1, nc
            ang = 0.d0
            do k = 1, 3
                if (ico(k) .eq. 0) cycle
                call cesexi('C', jod, jol, cells(ic), 1_8, 1_8, ico(k), iad)
                if (iad .gt. 0) ang(k) = vori(iad)
            end do
            call matrot(ang, pgl(:, :, ic))
        end do
        call detrsd('CHAM_ELEM_S', ceso)
    end subroutine bar_elem_pgl
!
! Axes of the path on each segment, from the local axes pgl of its element:
! (x, y, z) for an element described along the path; for an element
! described against it, x is reversed together with one of y and z, so
! that the axes stay direct: y (pi about z, default orientation of a
! horizontal element) or z (pi about y, as with VECT_Y or ANGL_VRIL). The
! choice keeps y closest to the y of the path on the previous segment, or
! on the first segment described along the path; pi about z if there is
! none. Signs sy, sz of the local y, z axes.
    subroutine bar_path_axes(ns, prev, pgl, sy, sz)
        integer(kind=8), intent(in) :: ns
        aster_logical, intent(in) :: prev(ns)
        real(kind=8), intent(in) :: pgl(3, 3, ns)
        real(kind=8), intent(out) :: sy(ns), sz(ns)
        integer(kind=8) :: m, k
        real(kind=8) :: yref(3)
        logical :: lref
        lref = .false.
        do k = 1, ns
            if (.not. prev(k)) then
                yref = pgl(2, :, k)
                lref = .true.
                exit
            end if
        end do
        do m = 1, ns
            sy(m) = 1.d0
            sz(m) = 1.d0
            if (prev(m)) then
                sy(m) = -1.d0
                if (lref) then
                    if (dot_product(pgl(2, :, m), yref) .gt. 0.d0) then
                        sy(m) = 1.d0
                        sz(m) = -1.d0
                    end if
                end if
            end if
            yref = sy(m)*pgl(2, :, m)
            lref = .true.
        end do
    end subroutine bar_path_axes
!
! Geometry of the path of the ordered group of nodes grno.
    subroutine bar_path_geom(model, carael, grno, pg)
        character(len=8), intent(in) :: model, carael
        character(len=24), intent(in) :: grno
        type(bar_path_geo), intent(out) :: pg
        character(len=8), parameter :: nochm = ' '
        character(len=8) :: mesh
        integer(kind=8) :: m, nc, k, ns
        integer(kind=8), allocatable :: ic(:)
        type(pco_elem), allocatable :: ec(:)
        real(kind=8), pointer :: coor(:) => null()
        call bar_path(model, grno, pg%pno, pg%pcel, pg%prev, pg%pabs, pg%lcur)
        ns = size(pg%pcel)
        pg%ns = ns
        allocate (pg%pgl(3, 3, ns), pg%sy(ns), pg%sz(ns), pg%xn(3, ns+1), pg%els(ns))
        call bar_elem_pgl(carael, ns, pg%pcel, pg%pgl)
        call bar_path_axes(ns, pg%prev, pg%pgl, pg%sy, pg%sz)
        call dismoi('NOM_MAILLA', model, 'MODELE', repk=mesh)
        call jeveuo(mesh//'.COORDO    .VALE', 'L', vr=coor)
        do m = 1, ns+1
            pg%xn(:, m) = coor(3*(pg%pno(m)-1)+1:3*pg%pno(m))
        end do
        nc = count(pg%lcur)
        if (nc .gt. 0) then
            allocate (ic(nc), ec(nc))
            k = 0
            do m = 1, ns
                if (.not. pg%lcur(m)) cycle
                k = k+1
                ic(k) = m
            end do
            call pco_cells(model, carael, nochm, nc, pg%pcel(ic), ec)
            do k = 1, nc
                pg%els(ic(k)) = ec(k)
            end do
        end if
    end subroutine bar_path_geom
!
! At the abscissa s of the path, seen from its segment m: point x of the axis,
! axes of the path (t along the path, y and z: local axes of the cell with
! the signs sy, sz), angular rate om of these axes along the path
! (d a / ds = om x a; zero on a straight cell) and local abscissa sl in the
! cell.
    subroutine bar_path_at(pg, m, s, x, t, y, z, om, sl)
        type(bar_path_geo), intent(in) :: pg
        integer(kind=8), intent(in) :: m
        real(kind=8), intent(in) :: s
        real(kind=8), intent(out) :: x(3), t(3), y(3), z(3), om(3)
        real(kind=8), intent(out), optional :: sl
        real(kind=8) :: r, sg, xl, lam(3, 3)
        sg = 1.d0
        if (pg%prev(m)) sg = -1.d0
        om = 0.d0
        xl = s-pg%pabs(m)
        if (pg%prev(m)) xl = pg%pabs(m+1)-s
        if (pg%lcur(m)) then
            call pco_point(pg%els(m), xl, x, lam)
            t = sg*lam(:, 1)
            y = pg%sy(m)*lam(:, 2)
            z = pg%sz(m)*lam(:, 3)
            if (pg%els(m)%curved) om = sg*pg%els(m)%nrm/pg%els(m)%rad
        else
            r = (s-pg%pabs(m))/(pg%pabs(m+1)-pg%pabs(m))
            x = pg%xn(:, m)+r*(pg%xn(:, m+1)-pg%xn(:, m))
            t = sg*pg%pgl(1, :, m)
            y = pg%sy(m)*pg%pgl(2, :, m)
            z = pg%sz(m)*pg%pgl(3, :, m)
        end if
        if (present(sl)) sl = xl
    end subroutine bar_path_at
!
! Ordered path given by a group of nodes: nodes, curvilinear abscissae
! (sum of the chords of the straight cells and of the arc lengths of the
! curved POU_COURBE cells, SEG3 whose end nodes are consecutive nodes of the
! path), beam cell joining each pair of consecutive nodes, whether it runs
! from its node 2 to its node 1 and whether it is curved (pcur).
    subroutine bar_path(model, grno, pno, pcel, prev, pabs, pcur)
        character(len=8), intent(in) :: model
        character(len=24), intent(in) :: grno
        integer(kind=8), allocatable, intent(out) :: pno(:), pcel(:)
        aster_logical, allocatable, intent(out) :: prev(:)
        real(kind=8), allocatable, intent(out) :: pabs(:)
        aster_logical, allocatable, intent(out), optional :: pcur(:)
        character(len=8) :: mesh, kv(2)
        character(len=16) :: nomte
        character(len=19) :: ligrel
        integer(kind=8) :: i, m, nb, nn, ier, nbma, k
        aster_logical, allocatable :: lcur(:)
        type(pco_elem) :: el
        real(kind=8) :: xyz(3, 3)
        integer(kind=8), pointer :: gno(:) => null(), cnx(:) => null(), tyfe(:) => null()
        real(kind=8), pointer :: coor(:) => null()
        call dismoi('NOM_MAILLA', model, 'MODELE', repk=mesh)
        call dismoi('NB_MA_MAILLA', mesh, 'MAILLAGE', repi=nbma)
        call dismoi('NOM_LIGREL', model, 'MODELE', repk=ligrel)
        call jeveuo(ligrel//'.TYFE', 'L', vi=tyfe)
        call jeveuo(mesh//'.COORDO    .VALE', 'L', vr=coor)
        call jeexin(jexnom(mesh//'.GROUPENO', grno), ier)
        if (ier .eq. 0) call utmess('F', 'BARRE_7', sk=grno)
        call jelira(jexnom(mesh//'.GROUPENO', grno), 'LONUTI', nb)
        if (nb .lt. 2) call utmess('F', 'BARRE_7', sk=grno)
        call jeveuo(jexnom(mesh//'.GROUPENO', grno), 'L', vi=gno)
        allocate (pno(nb), pcel(nb-1), prev(nb-1), pabs(nb), lcur(nb-1))
        pno = gno(1:nb)
        pabs(1) = 0.d0
        do i = 1, nb-1
            pabs(i+1) = pabs(i)+sqrt(sum((coor(3*(pno(i+1)-1)+1:3*pno(i+1)) &
                                          -coor(3*(pno(i)-1)+1:3*pno(i)))**2))
            if (pabs(i+1)-pabs(i) .le. r8prem()) then
                kv(1) = int_to_char8(pno(i))
                kv(2) = int_to_char8(pno(i+1))
                call utmess('F', 'BARRE_14', nk=2, valk=kv)
            end if
            pcel(i) = 0
            prev(i) = .false.
            lcur(i) = .false.
            do m = 1, nbma
                if (tyfe(m) .le. 0) cycle
                call jelira(jexnum(mesh//'.CONNEX', m), 'LONMAX', nn)
                if (nn .eq. 3) then
                    call jenuno(jexnum('&CATA.TE.NOMTE', tyfe(m)), nomte)
                    if (nomte .ne. 'MECA_POU_COURBE') cycle
                else if (nn .ne. 2) then
                    cycle
                end if
                call jeveuo(jexnum(mesh//'.CONNEX', m), 'L', vi=cnx)
                if (cnx(1) .eq. pno(i) .and. cnx(2) .eq. pno(i+1)) then
                    pcel(i) = m
                    exit
                else if (cnx(2) .eq. pno(i) .and. cnx(1) .eq. pno(i+1)) then
                    pcel(i) = m
                    prev(i) = .true.
                    exit
                end if
            end do
            if (pcel(i) .eq. 0) then
                kv(1) = int_to_char8(pno(i))
                kv(2) = int_to_char8(pno(i+1))
                call utmess('F', 'BARRE_8', nk=2, valk=kv)
            end if
! curved cell: arc length through its three nodes
            if (nn .eq. 3) then
                lcur(i) = .true.
                do k = 1, 3
                    xyz(:, k) = coor(3*(cnx(k)-1)+1:3*cnx(k))
                end do
                call pco_init(xyz, [0.d0, 0.d0, 0.d0], el, ier)
                if (ier .ne. 0) call utmess('F', 'POUTRECOURBE_1', sk=int_to_char8(pcel(i)))
                pabs(i+1) = pabs(i)+el%leng
            end if
        end do
        if (present(pcur)) call move_alloc(lcur, pcur)
    end subroutine bar_path
!
! Table of span loads: the local rows (cell rcel, kind 1 concentrated or
! 2 distributed, local component lcmp, local abscissae, values) and, from
! the exact fixed-end forces of each loaded element, the equivalent nodal
! loads in global axes (rows NODALE). The table is created. With POU_D_TGV
! elements, the column BX holds the equivalent nodal bimoments (component
! GRX of the nodes). On the curved POU_COURBE cells the rows keep the axes
! lrep of their values (1 LOCAL: local axes of the arc at each point, 2
! GLOBAL, 3 PROJETE: global per unit projected length; column REPERE), the
! abscissae are arc abscissae and the nodal loads are the exact ones of the
! element (pco_loadvec).
    subroutine bar_load_table(resu, model, carael, chmat, nr, rcel, lkind, lcmp, lxa, lxb, lq, &
                              lrep)
        character(len=8), intent(in) :: resu, model, carael, chmat
        integer(kind=8), intent(in) :: nr, rcel(nr), lkind(nr), lcmp(nr)
        real(kind=8), intent(in) :: lxa(nr), lxb(nr), lq(3, nr)
        integer(kind=8), intent(in), optional :: lrep(nr)
!
        integer(kind=8), parameter :: nbpara = 17
        character(len=7), parameter :: repnam(3) = (/'LOCAL  ', 'GLOBAL ', 'PROJETE'/)
        character(len=16), parameter :: nompar(nbpara) = (/ &
                                        'TYPE            ', 'NUME_MAILLE     ', &
                                        'NUME_NOEUD      ', 'COMPOSANTE      ', &
                                        'REPERE          ', &
                                        'ABSC_DEBUT      ', 'ABSC_FIN        ', &
                                        'VALE_DEBUT      ', 'VALE_MILIEU     ', &
                                        'VALE_FIN        ', 'FX              ', &
                                        'FY              ', 'FZ              ', &
                                        'MX              ', 'MY              ', &
                                        'MZ              ', 'BX              '/)
        character(len=3), parameter :: typpar(nbpara) = (/'K8 ', 'I  ', 'I  ', 'K8 ', 'K8 ', &
                                                          'R  ', 'R  ', 'R  ', 'R  ', 'R  ', &
                                                          'R  ', 'R  ', 'R  ', 'R  ', 'R  ', &
                                                          'R  ', 'R  '/)
        character(len=2), parameter :: cmpnam(6) = (/'FX', 'FY', 'FZ', 'MX', 'MY', 'MZ'/)
        character(len=8) :: mesh, vk(3)
        integer(kind=8) :: ifm, niv, nbno, ncel, i, icel, m, nl, n1, n2, ier, vint(2), npar
        integer(kind=8), allocatable :: cells(:), nodes(:, :), lcel(:), kk(:), cc(:)
        real(kind=8), allocatable :: pgl(:, :, :), fnod(:, :), xa(:), xb(:), qq(:, :)
        type(bar_section), allocatable :: secs(:)
        aster_logical, allocatable :: nused(:)
        real(kind=8) :: f1(6), f2(6), fg(6), vreal(12), fb(2)
        aster_logical :: lwarp
        complex(kind=8) :: vc(1)
! curved cells
        aster_logical, allocatable :: lcur(:)
        integer(kind=8), allocatable :: ist(:), icu(:), nod_s(:, :), rr(:)
        type(bar_section), allocatable :: sec_s(:)
        real(kind=8), allocatable :: pgl_s(:, :, :)
        type(pco_elem), allocatable :: els(:)
        type(pco_load) :: ld
        real(kind=8) :: k22(6, 6), gg(12, 6), kel(12, 12), fc(12), pv(6)
        real(kind=8), parameter :: zero6(6) = 0.d0
        integer(kind=8) :: ns, nc, j
        integer(kind=8), pointer :: cnx(:) => null()
!
        call infniv(ifm, niv)
        allocate (rr(max(nr, 1)))
        rr = 1
        if (present(lrep)) rr(1:nr) = lrep
        call dismoi('NOM_MAILLA', model, 'MODELE', repk=mesh)
        call dismoi('NB_NO_MAILLA', mesh, 'MAILLAGE', repi=nbno)
        allocate (cells(max(nr, 1)), lcel(max(nr, 1)))
        ncel = 0
        do i = 1, nr
            icel = 0
            if (ncel .gt. 0) icel = findloc(cells(1:ncel), rcel(i), 1)
            if (icel .eq. 0) then
                ncel = ncel+1
                cells(ncel) = rcel(i)
                icel = ncel
            end if
            lcel(i) = icel
        end do
        allocate (nodes(2, max(ncel, 1)), secs(max(ncel, 1)), pgl(3, 3, max(ncel, 1)))
        allocate (lcur(max(ncel, 1)), ist(max(ncel, 1)), icu(max(ncel, 1)))
        lcur = .false.
        if (ncel .gt. 0) call pco_curved(model, ncel, cells(1:ncel), lcur(1:ncel))
        ns = 0
        nc = 0
        do icel = 1, ncel
            if (lcur(icel)) then
                nc = nc+1
                icu(nc) = icel
            else
                ns = ns+1
                ist(ns) = icel
            end if
        end do
        if (ns .gt. 0) then
            allocate (nod_s(2, ns), sec_s(ns), pgl_s(3, 3, ns))
            call bar_elem_data(model, carael, chmat, ns, cells(ist(1:ns)), nod_s, sec_s, pgl_s, &
                               span=ASTER_TRUE)
            do j = 1, ns
                nodes(:, ist(j)) = nod_s(:, j)
                secs(ist(j)) = sec_s(j)
                pgl(:, :, ist(j)) = pgl_s(:, :, j)
            end do
        end if
        allocate (fnod(7, nbno), nused(nbno))
        fnod = 0.d0
        nused = .false.
! curved cells: exact equivalent nodal loads of the element
        if (nc .gt. 0) then
            allocate (els(nc))
            call pco_cells(model, carael, chmat, nc, cells(icu(1:nc)), els)
            do j = 1, nc
                icel = icu(j)
                ld = pco_load()
                do i = 1, nr
                    if (lcel(i) .ne. icel) cycle
                    if (lkind(i) .eq. 1) then
                        pv = 0.d0
                        pv(lcmp(i)) = lq(1, i)
                        call pco_add_point(ld, lxa(i), pv, rr(i))
                    else
                        call pco_add_seg(ld, lcmp(i), lxa(i), lxb(i), lq(:, i), rr(i))
                    end if
                end do
                call pco_rigi(els(j), k22, gg, kel, ier)
                if (ier .ne. 0) call utmess('F', 'POUTRECOURBE_2', sk=int_to_char8(cells(icel)))
                call pco_loadvec(els(j), k22, gg, ld, zero6, fc)
                if (niv .ge. 2) then
                    write (ifm, '(A,I8,12(1X,ES14.6))') 'CHARGE BARRE ', cells(icel), fc
                end if
                call jeveuo(jexnum(mesh//'.CONNEX', cells(icel)), 'L', vi=cnx)
                n1 = cnx(1)
                n2 = cnx(2)
                nodes(1, icel) = n1
                nodes(2, icel) = n2
                fnod(1:6, n1) = fnod(1:6, n1)+fc(1:6)
                fnod(1:6, n2) = fnod(1:6, n2)+fc(7:12)
                nused(n1) = .true.
                nused(n2) = .true.
            end do
        end if
        do icel = 1, ncel
            if (lcur(icel)) cycle
            nl = count(lcel(1:nr) .eq. icel)
            allocate (kk(nl), cc(nl), xa(nl), xb(nl), qq(3, nl))
            m = 0
            do i = 1, nr
                if (lcel(i) .ne. icel) cycle
                m = m+1
                kk(m) = lkind(i)
                cc(m) = lcmp(i)
                xa(m) = lxa(i)
                xb(m) = lxb(i)
                qq(:, m) = lq(:, i)
            end do
            call bar_fixed_end(secs(icel), nl, kk, cc, xa, xb, qq, f1, f2, ier, fb)
            deallocate (kk, cc, xa, xb, qq)
            if (ier .ne. 0) call utmess('F', 'BARRE_15', sk=int_to_char8(cells(icel)))
            if (niv .ge. 2) then
                write (ifm, '(A,I8,12(1X,ES14.6))') 'CHARGE BARRE ', cells(icel), f1, f2
            end if
            n1 = nodes(1, icel)
            n2 = nodes(2, icel)
            fg(1:3) = matmul(transpose(pgl(:, :, icel)), f1(1:3))
            fg(4:6) = matmul(transpose(pgl(:, :, icel)), f1(4:6))
            fnod(1:6, n1) = fnod(1:6, n1)-fg
            fg(1:3) = matmul(transpose(pgl(:, :, icel)), f2(1:3))
            fg(4:6) = matmul(transpose(pgl(:, :, icel)), f2(4:6))
            fnod(1:6, n2) = fnod(1:6, n2)-fg
            fnod(7, n1) = fnod(7, n1)-fb(1)
            fnod(7, n2) = fnod(7, n2)-fb(2)
            nused(n1) = .true.
            nused(n2) = .true.
        end do
!
        lwarp = .false.
        do icel = 1, ncel
            if (lcur(icel)) cycle
            if (secs(icel)%eiw .gt. 0.d0) lwarp = .true.
        end do
        npar = nbpara-1
        if (lwarp) npar = nbpara
        call tbcrsd(resu, 'G')
        call tbajpa(resu, npar, nompar(1:npar), typpar(1:npar))
        do i = 1, nr
            if (lkind(i) .eq. 1) vk(1) = 'PONCT'
            if (lkind(i) .eq. 2) vk(1) = 'REPARTIE'
            vk(2) = cmpnam(lcmp(i))
            vk(3) = repnam(rr(i))
            vint(1) = rcel(i)
            vint(2) = 0
            vreal(1) = lxa(i)
            vreal(2) = lxb(i)
            vreal(3:5) = lq(:, i)
            vreal(6:12) = 0.d0
            call tbajli(resu, npar, nompar(1:npar), vint, vreal, vc, vk, 0_8)
        end do
        do i = 1, nbno
            if (.not. nused(i)) cycle
            vk(1) = 'NODALE'
            vk(2) = ' '
            vk(3) = ' '
            vint(1) = 0
            vint(2) = i
            vreal(1:5) = 0.d0
            vreal(6:12) = fnod(:, i)
            call tbajli(resu, npar, nompar(1:npar), vint, vreal, vc, vk, 0_8)
        end do
    end subroutine bar_load_table
!
! Values of the real column para of the rows of a table whose column TYPE
! is typ, in the order of the rows (tbexve would skip the empty cells of
! the other rows); fatal if one of these rows has no value
!
    subroutine bar_table_rows(tab, typ, para, v)
        character(len=*), intent(in) :: tab, typ, para
        real(kind=8), allocatable, intent(out) :: v(:)
!
        character(len=19) :: nomtab
        character(len=24) :: valk(3)
        integer(kind=8) :: nbpara, nblign, i, k, ityp, ipar
        integer(kind=8), pointer :: tbnp(:) => null(), ltyp(:) => null(), lval(:) => null()
        character(len=24), pointer :: tblp(:) => null()
        character(len=8), pointer :: vtyp(:) => null()
        real(kind=8), pointer :: vval(:) => null()
!
        nomtab = tab
        call jeveuo(nomtab//'.TBNP', 'L', vi=tbnp)
        nbpara = tbnp(1)
        nblign = tbnp(2)
        call jeveuo(nomtab//'.TBLP', 'L', vk24=tblp)
        ityp = 0
        ipar = 0
        do i = 1, nbpara
            if (tblp(1+4*(i-1)) .eq. 'TYPE') ityp = i
            if (tblp(1+4*(i-1)) .eq. para) ipar = i
        end do
        valk(1) = tab
        valk(2) = typ
        valk(3) = para
        if (ityp .eq. 0 .or. ipar .eq. 0) call utmess('F', 'BARRE_29', nk=3, valk=valk)
        if (tblp(1+4*(ityp-1)+1) (1:2) .ne. 'K8' .or. &
            tblp(1+4*(ipar-1)+1) (1:1) .ne. 'R') call utmess('F', 'BARRE_29', nk=3, valk=valk)
        call jeveuo(tblp(1+4*(ityp-1)+2), 'L', vk8=vtyp)
        call jeveuo(tblp(1+4*(ityp-1)+3), 'L', vi=ltyp)
        call jeveuo(tblp(1+4*(ipar-1)+2), 'L', vr=vval)
        call jeveuo(tblp(1+4*(ipar-1)+3), 'L', vi=lval)
        k = 0
        do i = 1, nblign
            if (ltyp(i) .eq. 1 .and. vtyp(i) .eq. typ) k = k+1
        end do
        allocate (v(k))
        k = 0
        do i = 1, nblign
            if (ltyp(i) .ne. 1 .or. vtyp(i) .ne. typ) cycle
            if (lval(i) .ne. 1) call utmess('F', 'BARRE_29', nk=3, valk=valk)
            k = k+1
            v(k) = vval(i)
        end do
    end subroutine bar_table_rows
!
! ----------------------------------------------------------------------
! Loads of the governing traffic arrangement in a detail table of
! CALC_TRAFIC (DETAIL='OUI'): the rows of line li, load ch and extremum ex
! without ORDONNEE; kind 1 for a force FORCE at ABSC, kind 2 for a uniform
! load FORCE_REPARTIE on [ABSC, ABSC_FIN]
!
    subroutine bar_traffic_rows(tab, li, ch, ex, kind, a, b, w)
        character(len=*), intent(in) :: tab, li, ch, ex
        integer(kind=8), allocatable, intent(out) :: kind(:)
        real(kind=8), allocatable, intent(out) :: a(:), b(:), w(:)
!
        character(len=16), parameter :: cols(8) = (/'LIGNE           ', 'CHARGE          ', &
                                                    'EXTREMUM        ', 'ABSC            ', &
                                                    'FORCE           ', 'ABSC_FIN        ', &
                                                    'FORCE_REPARTIE  ', 'ORDONNEE        '/)
        character(len=19) :: nomtab
        integer(kind=8) :: nbpara, nblign, i, k, m, ic(8)
        integer(kind=8), pointer :: tbnp(:) => null()
        character(len=24), pointer :: tblp(:) => null()
        type col_t
            integer(kind=8), pointer :: l(:) => null()
            real(kind=8), pointer :: r(:) => null()
            character(len=24), pointer :: k24(:) => null()
            character(len=8), pointer :: k8(:) => null()
        end type col_t
        type(col_t) :: c(8)
        aster_logical :: keep
!
        nomtab = tab
        call jeveuo(nomtab//'.TBNP', 'L', vi=tbnp)
        nbpara = tbnp(1)
        nblign = tbnp(2)
        call jeveuo(nomtab//'.TBLP', 'L', vk24=tblp)
        ic(:) = 0
        do i = 1, nbpara
            do k = 1, 8
                if (tblp(1+4*(i-1)) .eq. cols(k)) ic(k) = i
            end do
        end do
        if (any(ic(1:4) .eq. 0) .or. (ic(5) .eq. 0 .and. ic(7) .eq. 0)) then
            call utmess('F', 'BARRE_31', sk=tab)
        end if
        do k = 1, 8
            if (ic(k) .eq. 0) cycle
            i = ic(k)
            call jeveuo(tblp(4*(i-1)+4), 'L', vi=c(k)%l)
            select case (tblp(4*(i-1)+2) (1:3))
            case ('R  ')
                call jeveuo(tblp(4*(i-1)+3), 'L', vr=c(k)%r)
            case ('K24')
                call jeveuo(tblp(4*(i-1)+3), 'L', vk24=c(k)%k24)
            case ('K8 ')
                call jeveuo(tblp(4*(i-1)+3), 'L', vk8=c(k)%k8)
            case default
                call utmess('F', 'BARRE_31', sk=tab)
            end select
        end do
        if (.not. associated(c(1)%k24) .or. .not. associated(c(2)%k24) .or. &
            .not. associated(c(3)%k8) .or. .not. associated(c(4)%r)) then
            call utmess('F', 'BARRE_31', sk=tab)
        end if
        do m = 1, 2
            k = 0
            do i = 1, nblign
                keep = c(1)%l(i) .eq. 1 .and. c(2)%l(i) .eq. 1 .and. c(3)%l(i) .eq. 1 .and. &
                       c(4)%l(i) .eq. 1
                if (.not. keep) cycle
                if (c(1)%k24(i) .ne. li .or. c(2)%k24(i) .ne. ch .or. c(3)%k8(i) .ne. ex) cycle
                if (ic(8) .ne. 0) then
                    if (c(8)%l(i) .eq. 1) cycle
                end if
                if (ic(5) .ne. 0) then
                    if (c(5)%l(i) .eq. 1) then
                        k = k+1
                        if (m .eq. 2) then
                            kind(k) = 1
                            a(k) = c(4)%r(i)
                            b(k) = c(4)%r(i)
                            w(k) = c(5)%r(i)
                        end if
                        cycle
                    end if
                end if
                if (ic(6) .ne. 0 .and. ic(7) .ne. 0) then
                    if (c(6)%l(i) .eq. 1 .and. c(7)%l(i) .eq. 1) then
                        k = k+1
                        if (m .eq. 2) then
                            kind(k) = 2
                            a(k) = c(4)%r(i)
                            b(k) = c(6)%r(i)
                            w(k) = c(7)%r(i)
                        end if
                    end if
                end if
            end do
            if (m .eq. 1) allocate (kind(k), a(k), b(k), w(k))
        end do
    end subroutine bar_traffic_rows
!
!
! Loads applied inside the elements cells(1:nc) by the analysis of the order
! iord of result, as element loads: qn(k, j, ic) is the intensity per unit
! length of the component k (FX, FY, FZ, MX, MY, MZ, local axes) at the node j
! of the cell (linear in between), eth(ic) the mean thermal strain of the
! cell. As the elements (ptforp, te0150, te0144):
!   - FORCE_POUTRE: values constant on the element (real) or functions of
!     X, Y, Z, INST evaluated at the nodes, in global axes (REP 0, 'GLOBAL')
!     or local axes (REP 1, 'LOCAL');
!   - PESANTEUR: rho A g along the direction of the load;
!   - each load times its multiplier function at the instant of the order;
!   - temperature (command variable TEMP): eth = ALPHA (Tm - Tref), Tm and
!     Tref the means over the Gauss points (moytem, verifm with ALPHA
!     constant).
! The other loads acting inside the elements (FORCE_POUTRE of type VENT,
! PRE_EPSI, ROTATION) are reported once (alarm BARRE_32) and not taken.
! On a variable section, FORCE_POUTRE and PESANTEUR are reported (alarm
! BARRE_33) and not taken.
    subroutine bar_analysis_loads(result, iord, model, chmat, carael, nc, cells, nodes, &
                                  pgl, secs, qn, eth)
        character(len=8), intent(in) :: result, model, chmat, carael
        integer(kind=8), intent(in) :: iord, nc, cells(nc), nodes(2, nc)
        real(kind=8), intent(in) :: pgl(3, 3, nc)
        type(bar_section), intent(in) :: secs(nc)
        real(kind=8), intent(out) :: qn(6, 2, nc), eth(nc)
!
        character(len=8), parameter :: nf(7) = (/'FX      ', 'FY      ', 'FZ      ', &
                                                 'MX      ', 'MY      ', 'MZ      ', &
                                                 'REP     '/)
        character(len=8), parameter :: npe(4) = (/'G       ', 'AG      ', 'BG      ', &
                                                  'CG      '/)
        character(len=8), parameter :: npar(4) = (/'X       ', 'Y       ', 'Z       ', &
                                                   'INST    '/)
        character(len=19) :: llist, carte, cesf, cvar, cref, csv, csr
        character(len=8) :: charge, gd, k8b
        character(len=24) :: nomfct
        character(len=2) :: codret
        integer(kind=8) :: iexcit, nbchar, ich, iret, ier, ic, numa, k, j, jfd, jfl, iad
        integer(kind=8) :: icf(7), jvd, jvl, jrd, jrl, itemp, nbcvrc, npt, ipt, nt, iad2
        real(kind=8) :: inst, fmul, q(6, 2), v(4), xg(3), tm, trm, rep
        aster_logical :: glob
        real(kind=8), pointer :: fv(:) => null(), vv(:) => null(), vr(:) => null()
        character(len=8), pointer :: fk(:) => null(), fc(:) => null()
        character(len=8), pointer :: cvarc(:) => null(), cvcmp(:) => null()
        character(len=24), pointer :: lname(:) => null(), lfunc(:) => null()
        real(kind=8), pointer :: coor(:) => null()
        integer(kind=8) :: jinst
        character(len=8) :: mesh
!
        qn = 0.d0
        eth = 0.d0
        k8b = ' '
        call dismoi('NOM_MAILLA', model, 'MODELE', repk=mesh)
        call jeveuo(mesh//'.COORDO    .VALE', 'L', vr=coor)
        inst = 0.d0
        call rsexpa(result, 0_8, 'INST', iret)
        if (iret .ne. 0) then
            call rsadpa(result, 'L', 1_8, 'INST', iord, 0_8, sjv=jinst, styp=k8b)
            inst = zr(jinst)
        end if
!
! - Loads of the order
        llist = ' '
        call rs_get_listload(result, iord, llist, iexcit)
        nbchar = 0
        if (llist .ne. ' ') call getNbLoadsFromList(llist, nbchar)
        if (nbchar .gt. 0) then
            call jeveuo(llist//'.LCHA', 'L', vk24=lname)
            call jeveuo(llist//'.FCHA', 'L', vk24=lfunc)
        end if
        cesf = '&&BARRE.CHARGE'
        do ich = 1, nbchar
            charge = lname(ich) (1:8)
            nomfct = lfunc(ich)
            fmul = 1.d0
            if (nomfct .ne. ' ') call fointe('F', nomfct, 1_8, ['INST'], [inst], fmul, ier)
            call jeexin(charge//'.CHME.EPSIN.DESC', iret)
            if (iret .ne. 0) call utmess('A', 'BARRE_32', nk=2, valk=(/charge, 'PRE_EPSI'/))
            call jeexin(charge//'.CHME.ROTAT.DESC', iret)
            if (iret .ne. 0) call utmess('A', 'BARRE_32', nk=2, valk=(/charge, 'ROTATION'/))
! FORCE_POUTRE
            carte = charge//'.CHME.F1D1D'
            call jeexin(carte//'.DESC', iret)
            if (iret .ne. 0) then
                call dismoi('NOM_GD', carte, 'CARTE', repk=gd)
                call carces(carte, 'ELEM', ' ', 'V', cesf, 'A', iret)
                call jeveuo(cesf//'.CESD', 'L', jfd)
                call jeveuo(cesf//'.CESL', 'L', jfl)
                call jeveuo(cesf//'.CESC', 'L', vk8=fc)
                do k = 1, 7
                    icf(k) = findloc(fc, nf(k), 1)
                end do
                if (gd .eq. 'FORC_R') then
                    call jeveuo(cesf//'.CESV', 'L', vr=fv)
                else
                    call jeveuo(cesf//'.CESV', 'L', vk8=fk)
                end if
                do ic = 1, nc
                    numa = cells(ic)
                    q = 0.d0
                    if (gd .eq. 'FORC_R') then
                        rep = 0.d0
                        if (icf(7) .gt. 0) then
                            call cesexi('C', jfd, jfl, numa, 1_8, 1_8, icf(7), iad)
                            if (iad .gt. 0) rep = abs(fv(iad))
                        end if
                        do k = 1, 6
                            if (icf(k) .eq. 0) cycle
                            call cesexi('C', jfd, jfl, numa, 1_8, 1_8, icf(k), iad)
                            if (iad .gt. 0) q(k, :) = fv(iad)
                        end do
                        glob = rep .lt. 1.d-3
                        if (rep .gt. 1.001d0 .and. maxval(abs(q)) .gt. 0.d0) then
                            call utmess('A', 'BARRE_32', nk=2, valk=(/charge, 'VENT    '/))
                            cycle
                        end if
                    else
                        glob = .true.
                        if (icf(7) .gt. 0) then
                            call cesexi('C', jfd, jfl, numa, 1_8, 1_8, icf(7), iad)
                            if (iad .gt. 0) then
                                if (fk(iad) .eq. 'LOCAL') glob = .false.
                                if (fk(iad) .eq. 'VENT') then
                                    call utmess('A', 'BARRE_32', nk=2, &
                                                valk=(/charge, 'VENT    '/))
                                    cycle
                                end if
                            end if
                        end if
                        do j = 1, 2
                            xg = coor(3*(nodes(j, ic)-1)+1:3*nodes(j, ic))
                            v(1:3) = xg
                            v(4) = inst
                            do k = 1, 6
                                if (icf(k) .eq. 0) cycle
                                call cesexi('C', jfd, jfl, numa, 1_8, 1_8, icf(k), iad)
                                if (iad .le. 0) cycle
                                call fointe('F', fk(iad), 4_8, npar, v, q(k, j), ier)
                            end do
                        end do
                    end if
                    if (glob) then
                        do j = 1, 2
                            q(1:3, j) = matmul(pgl(:, :, ic), q(1:3, j))
                            q(4:6, j) = matmul(pgl(:, :, ic), q(4:6, j))
                        end do
                    end if
                    qn(:, :, ic) = qn(:, :, ic)+fmul*q
                end do
                call detrsd('CHAM_ELEM_S', cesf)
            end if
! PESANTEUR
            carte = charge//'.CHME.PESAN'
            call jeexin(carte//'.DESC', iret)
            if (iret .ne. 0) then
                call carces(carte, 'ELEM', ' ', 'V', cesf, 'A', iret)
                call jeveuo(cesf//'.CESD', 'L', jfd)
                call jeveuo(cesf//'.CESL', 'L', jfl)
                call jeveuo(cesf//'.CESC', 'L', vk8=fc)
                call jeveuo(cesf//'.CESV', 'L', vr=fv)
                do k = 1, 4
                    icf(k) = findloc(fc, npe(k), 1)
                end do
                do ic = 1, nc
                    v = 0.d0
                    do k = 1, 4
                        if (icf(k) .eq. 0) cycle
                        call cesexi('C', jfd, jfl, cells(ic), 1_8, 1_8, icf(k), iad)
                        if (iad .gt. 0) v(k) = fv(iad)
                    end do
                    q(1:3, 1) = matmul(pgl(:, :, ic), secs(ic)%rho*secs(ic)%a*v(1)*v(2:4))
                    qn(1:3, 1, ic) = qn(1:3, 1, ic)+fmul*q(1:3, 1)
                    qn(1:3, 2, ic) = qn(1:3, 2, ic)+fmul*q(1:3, 1)
                end do
                call detrsd('CHAM_ELEM_S', cesf)
            end if
        end do
!
! the distributed load vector of a variable-section element (ptfop1) is
! approximate: its span loads are not reproduced
        do ic = 1, nc
            if (secs(ic)%tvar .ne. 0 .and. maxval(abs(qn(:, :, ic))) .gt. 0.d0) then
                call utmess('A', 'BARRE_33', sk=int_to_char8(cells(ic)))
                qn(:, :, ic) = 0.d0
            end if
        end do
!
! - Thermal strain
        call jeexin(chmat//'.CVRCVARC', iret)
        if (iret .eq. 0) return
        call jeveuo(chmat//'.CVRCVARC', 'L', vk8=cvarc)
        call jeveuo(chmat//'.CVRCCMP', 'L', vk8=cvcmp)
        call jelira(chmat//'.CVRCVARC', 'LONMAX', nbcvrc)
        itemp = 0
        do k = 1, nbcvrc
            if (cvarc(k) .eq. 'TEMP' .and. cvcmp(k) .eq. 'TEMP') itemp = k
        end do
        if (itemp .eq. 0) return
        cvar = '&&BARRE.VARC'
        cref = '&&BARRE.VREF'
        csv = '&&BARRE.VARCS'
        csr = '&&BARRE.VREFS'
        call vrcins(model, chmat, carael, inst, cvar, codret)
        call vrcref(model, chmat, carael, cref)
        call celces(cvar, 'V', csv)
        call celces(cref, 'V', csr)
        call jeveuo(csv//'.CESD', 'L', jvd)
        call jeveuo(csv//'.CESL', 'L', jvl)
        call jeveuo(csv//'.CESV', 'L', vr=vv)
        call jeveuo(csr//'.CESD', 'L', jrd)
        call jeveuo(csr//'.CESL', 'L', jrl)
        call jeveuo(csr//'.CESV', 'L', vr=vr)
        do ic = 1, nc
            numa = cells(ic)
            npt = zi(jvd-1+5+4*(numa-1)+1)
            tm = 0.d0
            trm = 0.d0
            nt = 0
            do ipt = 1, npt
                call cesexi('C', jvd, jvl, numa, ipt, 1_8, itemp, iad)
                call cesexi('C', jrd, jrl, numa, ipt, 1_8, itemp, iad2)
                if (iad .le. 0 .or. iad2 .le. 0) cycle
! undefined values are NaN
                if (vv(iad) .ne. vv(iad) .or. vr(iad2) .ne. vr(iad2)) cycle
                tm = tm+vv(iad)
                trm = trm+vr(iad2)
                nt = nt+1
            end do
            if (nt .gt. 0) eth(ic) = secs(ic)%alpha*(tm-trm)/dble(nt)
        end do
        call detrsd('CHAM_ELEM', cvar)
        call detrsd('CHAM_ELEM', cref)
        call detrsd('CHAM_ELEM_S', csv)
        call detrsd('CHAM_ELEM_S', csr)
    end subroutine bar_analysis_loads
!
end module barre_aster_module
