// Surface IDs for the four 1672 × 941 compositions. Coordinates are in the
// artwork's camera space. Foreground silhouettes clip the distant 3D set.
const WALL = 0, WORLD = 1, WOOD = 2, GLASS = 3, BRASS = 4, PAINT = 5;
const ROAD = 6, WATER = 7, SCOPE = 8, FABRIC = 9, KEYS = 10, DISPLAY = 11;

export function makeMaterials(index) {
    const atlas = document.createElement('canvas');
    atlas.width = 1672;
    atlas.height = 941;
    const ctx = atlas.getContext('2d', { alpha: false, willReadFrequently: true });
    function fill(id, shape) {
        // A second, non-linear channel distinguishes a solid ID from coverage
        // blended between two unrelated surfaces at a path boundary.
        ctx.fillStyle = 'rgb(' + id * 20 + ',' + id * id * 2 + ',0)';
        if (Array.isArray(shape)) ctx.fillRect(...shape);
        else ctx.fill(new Path2D(shape));
    }

    if (index === 2) {
        fill(WORLD, 'M0 0H1672V675L542 723V760H0Z');
        // The existing branches, distant headland and guardrail are foreground scenery.
        fill(WALL, 'M0 445Q200 392 365 457L551 480 657 558 812 645 906 674 954 696 794 731 637 718 536 724 535 770H0Z');
        fill(WALL, 'M1596 463L1672 416V687L1525 688 1470 623Z');
        fill(ROAD, 'M285 820L575 803 1021 774 1672 783V941H0V878Z');
        fill(PAINT, 'M995 777L989 734 1000 699Q1006 673 1078 661L1109 658 1147 608Q1167 577 1216 579Q1318 572 1360 581Q1392 583 1474 636L1540 638 1574 643 1562 665 1545 674 1576 705 1581 726 1590 733 1584 781 1543 799 1480 807 1280 809 1238 827 1201 811 1045 803Z');
        fill(GLASS, 'M1118 656L1163 607Q1177 584 1219 598L1287 651Z');
        fill(GLASS, 'M1262 595Q1327 581 1372 593L1469 635 1350 641Z');
        fill(GLASS, 'M1090 649A12 10 0 1 0 1114 649A12 10 0 1 0 1090 649');
        fill(BRASS, 'M1318 728L1327 707 1572 701 1579 721Z');
        fill(FABRIC, 'M1004 745Q1004 683 1042 697Q1064 705 1075 761L1067 799 1016 801ZM1194 774Q1192 683 1245 698Q1287 713 1282 791L1262 830H1201Z');
    } else {
        // Rain only falls on exposed glass, behind the mullions, lamps and screens.
        const hardware = index === 1;
        const edge = hardware ? 798 : 815;
        const bars = hardware ? [833, 857, 1025, 1049, 1428, 1453, 1551, 121, 146] :
            [838, 866, 1005, 1031, 1398, 1427, 1579, 97, 118];
        for (const [x, right] of [[edge,bars[0]],[bars[1],bars[2]],[bars[3],bars[4]],[bars[5],bars[6]]]) {
            fill(WORLD, [x,0,right-x,bars[7]]);
            fill(WORLD, [x,bars[8],right-x,548-bars[8]]);
        }
        // The leaves and nearby buildings stay on the near side of the bay.
        fill(WALL, 'M800 249L867 269 892 294 956 287 990 332 1011 344 1031 430 1065 555H800Z');
        if (hardware) {
            fill(WALL, 'M1045 366H1101V382L1126 379V550H1045ZM1265 550V477L1298 463H1331V401L1425 397V550Z');
            fill(WALL, 'M1442 0H1672V349L1549 248 1534 208 1542 146 1496 111Z');
        } else {
            fill(WALL, 'M1030 350H1052V328H1117V343H1160V417H1030ZM1384 550L1391 392 1466 382 1521 298 1584 253V551Z');
            fill(WALL, 'M1468 0H1672V400L1570 295 1541 261 1526 220 1551 165 1520 87Z');
        }
    }

    if (index === 0) {
        fill(WOOD, 'M540 888L745 746H1672V887Z');
        fill(FABRIC, 'M762 875L857 791H1527L1600 880Z');
        fill(WALL, 'M776 779V382L786 381 787 353 818 349 844 353 881 360 886 389 991 402V753Z');
        fill(GLASS, 'M798 392L982 413V749L798 765Z');
        fill(WALL, [990,420,416,250]);
        fill(BRASS, [1026,392,326,22]);
        fill(DISPLAY, [999,430,398,224]);
        fill(WATER, 'M1000 607L1146 593H1396V653H1129L1091 634 1044 622Z');
        fill(WALL, 'M1361 725L1413 645 1428 477 1654 462 1647 654 1603 753 1641 809H1426L1424 749Z');
        fill(GLASS, 'M1424 632L1438 490 1646 472 1635 640Z');
        fill(BRASS, 'M1365 725L1413 646 1640 651 1599 748Z');
        fill(FABRIC, 'M1058 793Q1055 727 1113 709Q1266 653 1314 789L1313 806H1056Z');
        fill(KEYS, 'M946 864L982 798H1288L1319 865Z');
    }
    if (index === 1) {
        fill(WOOD, 'M409 858L750 628 1672 616V920Z');
        fill(FABRIC, 'M730 821L903 668 1606 671 1536 858Z');
        fill(BRASS, 'M1358 363Q1364 316 1440 294L1467 236 1496 227 1521 293 1647 375V396L1583 575V607L1638 616 1635 652 1479 650 1480 609 1560 602 1561 558 1623 389 1510 310 1522 409Q1459 412 1358 363');
        fill(WALL, 'M894 763L1004 411 1231 424 1241 447 1132 797Z');
        fill(SCOPE, 'M1026 443L1194 452 1159 583 988 572Z');
        fill(BRASS, 'M1275 755L1340 684 1518 681 1519 760 1462 778Z');
    }
    if (index === 3) {
        fill(WALL, [980,322,548,257]);
        fill(DISPLAY, [992,330,527,238]);
        fill(BRASS, 'M907 591L913 451 950 440 973 450 976 595Z');
        fill(WOOD, [840,596,751,17]);
        fill(WOOD, 'M607 838L705 725H1624L1672 780V842H607Z');
        fill(FABRIC, 'M665 846L713 727Q836 696 842 739Q904 688 970 728L1022 836Z');
        fill(KEYS, 'M1019 815L1047 710 1307 720 1325 833 1060 831ZM1358 807L1390 725 1530 727 1563 825H1514L1490 799H1411L1392 825Z');
        fill(GLASS, 'M1102 719L1255 727 1239 815 1080 806Z');
    }
    // Upload the material indices as a compact, unfiltered single-channel texture.
    const bytes = ctx.getImageData(0,0,atlas.width,atlas.height).data;
    const ids = new Uint8Array(atlas.width * atlas.height);
    for (let i = 0; i < ids.length; i++) {
        const value = bytes[4 * i] / 20;
        if (bytes[4 * i + 1] === value * value * 2) ids[i] = value;
    }
    return ids;
}
