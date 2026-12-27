"use strict";

const zoneSource = typeof module !== "undefined" && module.exports ? require("./zones") : BASE_ZONES;
const layout = typeof module !== "undefined" && module.exports ? require("./level-features").LevelLayout : LevelLayout;

const WING_WIDTH = 840;
const WING_HEIGHT = 462;
const ANNEX_LEFT = 843 + WING_WIDTH;
const ANNEX_WIDTH = 320;
const WORLD_WIDTH = 900 + WING_WIDTH + ANNEX_WIDTH;
const WORLD_HEIGHT = 510 + WING_HEIGHT;
const WING_OFFSETS = { nw: [0, 0], ne: [WING_WIDTH, 0], sw: [0, WING_HEIGHT], se: [WING_WIDTH, WING_HEIGHT] };
const WORLD_FACE = { left: 56, top: 49, right: ANNEX_LEFT + ANNEX_WIDTH, bottom: 460 + WING_HEIGHT };
const WORLD_EDGE = [
  [43, 36, WORLD_FACE.right - 29, 13],
  [43, WORLD_FACE.bottom, WORLD_FACE.right - 29, 14],
  [43, 49, 13, WORLD_FACE.bottom - 49],
  [WORLD_FACE.right, 49, 14, WORLD_FACE.bottom - 49],
];

const EXPANSIONS = [
  {
    core: "nw", title: "ТАНЦПОЛ", connections: [[235, 70], [249, 96], [318, 104], [471, 104]], exit: ["se", 753, 376],
    wings: {
      ne: {
        title: "ЗАКУЛИСЬЕ", base: "#402649",
        rooms: [
          [101, 49, 311, 165, "#512a54", "ЗВУКОРЕЖИССЁРСКАЯ", [["s", 172], ["e", 82]]],
          [505, 49, 294, 180, "#443656", "ГРИМЁРНЫЕ", [["s", 107], ["w", 101]]],
        ],
        lanes: [[56, 233, 787, 60], [412, 71, 93, 162], [419, 293, 104, 167]],
        props: [...layout.station("console", 170, 68, 132, 25, "s", 2),
          ["speaker", 119, 68, 42, 45], ["speaker", 310, 68, 42, 45],
          ["vending", 568, 68, 33, 48], ["sofa", 641, 68, 134, 27], ["table", 692, 134, 48, 34],
          ["rack", 73, 418, 150, 31, "n"], ...layout.row("speaker", 244, 400, 44, 49, 2, 6, "n"),
          ["bar", 639, 419, 179, 30, "n"], ["planter", 591, 412, 37, 37]],
        lights: [[204, 74, "#f371bc"], [342, 217, "#bd6eff"], [607, 64, "#ed8ac8"], [782, 217, "#8c68fa"], [444, 346, "#8274ff"], [774, 418, "#f66ca6"]],
        guards: [[203, 153, "shooter", 1.6], [606, 161, "patrol", 2], [257, 314, "patrol", .9], [679, 309, "shooter", 2.8]],
        supplies: [[372, 160], [535, 398]],
      },
      sw: {
        title: "НАКАТ", base: "#3d233b",
        rooms: [
          [56, 92, 262, 157, "#593247", "ГАРДЕРОБ", [["e", 76], ["s", 119]]],
          [471, 300, 322, 160, "#55334d", "БАР", [["n", 128], ["w", 72]]],
        ],
        lanes: [[69, 250, 764, 49], [322, 50, 93, 199]],
        props: [["rack", 75, 109, 196, 25], ["rack", 75, 144, 30, 80, "e"], ["sofa", 231, 205, 69, 23, "n"],
          ...layout.row("booth", 78, 383, 111, 62, 2, 48), ["bar", 745, 321, 28, 99, "w"],
          ["speaker", 489, 316, 33, 23], ["booth", 516, 62, 112, 56], ["planter", 637, 62, 44, 44]],
        lights: [[172, 81, "#f774a9"], [305, 192, "#e65ac4"], [525, 284, "#f3a978"], [765, 404, "#ff6daa"], [802, 200, "#8586f5"]],
        guards: [[241, 150, "patrol", .5], [390, 285, "shooter", -1.6], [665, 354, "patrol", 2.1], [747, 169, "patrol", 2.8]],
        supplies: [[157, 176], [712, 389]],
      },
      se: {
        title: "ПОГРУЗОЧНАЯ", base: "#322c41",
        rooms: [
          [101, 49, 270, 172, "#423050", "СКЛАД СВЕТА", [["s", 110], ["e", 84]]],
          [529, 290, 271, 170, "#293f49", "СЛУЖЕБНЫЙ ВЫХОД", [["w", 81], ["n", 132]]],
        ],
        lanes: [[56, 223, 787, 63], [419, 49, 104, 174]],
        props: [["rack", 121, 68, 134, 34], ["speaker", 266, 68, 51, 53],
          ["workbench", 608, 62, 129, 30], ["spools", 746, 62, 65, 50],
          ...layout.row("crate", 110, 309, 49, 49, 3, 5), ["rack", 303, 417, 137, 32, "n"],
          ...layout.station("desk", 556, 307, 65, 24, "s")],
        lights: [[152, 84, "#a785f0"], [337, 210, "#ed8ce8"], [783, 228, "#84d9e3"], [316, 405, "#bc75eb"], [621, 304, "#84e1ce"], [781, 405, "#a8efb5"]],
        guards: [[212, 166, "shooter", .5], [508, 208, "patrol", 1.3], [352, 335, "patrol", -.3], [647, 359, "shooter", 2.9]],
        supplies: [[597, 171], [580, 400]],
      },
    },
  },
  {
    core: "ne", title: "УЗЕЛ СВЯЗИ", roomPattern: "concrete", connections: [[304, 96], [248, 96], [433, 104], [474, 104]], exit: ["sw", 136, 371],
    wings: {
      nw: {
        title: "МАШИННЫЙ ЗАЛ", base: "#233b51",
        rooms: [
          [56, 49, 433, 179, "#254d59", "СЕРВЕРНЫЙ ЗАЛ", [["s", 235], ["e", 109]]],
          [562, 293, 235, 167, "#363c59", "ЯДРО", [["w", 70], ["n", 139]]],
        ],
        lanes: [[56, 232, 787, 56], [381, 288, 104, 172], [107, 167, 355, 47]],
        props: [...layout.row("server", 115, 68, 43, 96, 4, 49),
          ["console", 752, 318, 26, 95, "w"], ["rack", 587, 310, 68, 20],
          ...layout.row("fan", 79, 384, 67, 60, 2, 48), ["workbench", 268, 416, 106, 28, "n"],
          ...layout.row("server", 652, 103, 46, 88, 2, 55)],
        lights: [[151, 81, "#55d6ef"], [368, 78, "#79e5fd"], [499, 230, "#70baff"], [676, 307, "#d394f3"], [152, 358, "#5fa8ea"], [815, 224, "#84f4fd"]],
        guards: [[366, 151, "shooter", 1.45], [429, 286, "patrol", 2.2], [628, 160, "breacher", 1.2], [654, 377, "shooter", -1.1]],
        supplies: [[347, 200], [487, 387]],
      },
      sw: {
        title: "КОНТРОЛЬ ДОСТУПА", base: "#343551",
        rooms: [
          [56, 263, 308, 154, "#334957", "КОНТРОЛЬ ДОСТУПА", [["n", 172], ["e", 80], ["s", 159]]],
          [494, 49, 305, 186, "#51405b", "РЕМОНТ", [["w", 106], ["s", 108]]],
        ],
        lanes: [[381, 49, 104, 411], [56, 201, 309, 56], [486, 236, 357, 62]],
        props: [...layout.station("console", 76, 281, 114, 26, "s"), ["server", 265, 281, 38, 72],
          ["workbench", 565, 68, 146, 30], ["spools", 716, 68, 60, 48],
          ...layout.row("server", 86, 95, 46, 83, 3, 54),
          ...layout.row("server", 549, 331, 45, 76, 2, 58), ["fan", 749, 385, 57, 56]],
        lights: [[147, 275, "#76e5d7"], [347, 393, "#57c6df"], [539, 91, "#f0ac86"], [759, 215, "#e078b5"], [408, 259, "#b586ec"]],
        guards: [[171, 361, "breacher", .6], [372, 120, "shooter", 1.8], [652, 172, "patrol", 2.2], [726, 310, "shooter", 2.9]],
        supplies: [[219, 217], [489, 394]],
      },
      se: {
        title: "ОХЛАЖДЕНИЕ", base: "#272e4d",
        rooms: [
          [103, 49, 292, 213, "#324a58", "НАСОСНАЯ", [["e", 124], ["s", 120]]],
          [500, 294, 292, 166, "#443856", "РЕЗЕРВНОЕ ПИТАНИЕ", [["w", 81], ["n", 130]]],
        ],
        lanes: [[56, 266, 355, 58], [420, 49, 75, 411], [495, 192, 348, 60]],
        props: [...layout.row("turbine", 126, 68, 78, 76, 2, 58), ["workbench", 555, 61, 149, 31],
          ["fan", 745, 61, 64, 64], ["server", 553, 313, 40, 74], ["server", 679, 313, 40, 74],
          ["rack", 94, 419, 135, 32, "n"], ["spools", 240, 396, 63, 55]],
        lights: [[204, 91, "#67ddef"], [396, 212, "#79e5d5"], [597, 115, "#e6a668"], [776, 292, "#b58de6"], [304, 418, "#807ce4"]],
        guards: [[240, 221, "patrol", 1.8], [434, 212, "shooter", 2.1], [752, 377, "breacher", 2.8], [460, 374, "patrol", 2.9]],
        supplies: [[361, 286], [773, 247]],
      },
    },
  },
  {
    core: "sw", title: "АНТЕННЫЙ ПОЛИГОН", roomPattern: "concrete", connections: [[249, 96], [306, 96], [454, 104], [452, 104]], exit: ["ne", 745, 112],
    wings: {
      nw: {
        title: "САД НА КРЫШЕ", base: "#263c43",
        rooms: [
          [105, 49, 311, 185, "#335b50", "ЗИМНИЙ САД", [["s", 154], ["e", 96]]],
          [530, 286, 263, 174, "#2c4f53", "ТЕПЛИЦА", [["n", 117], ["w", 76]]],
        ],
        lanes: [[56, 235, 787, 50], [420, 286, 86, 174]],
        props: [...layout.row("planter", 125, 68, 71, 45, 3, 10), ["sofa", 126, 189, 85, 25, "n"],
          ["planter", 551, 304, 56, 25], ["planter", 707, 304, 64, 107], ["planter", 551, 396, 56, 22],
          ["planter", 70, 403, 76, 45], ["lounge", 153, 403, 111, 45, "n"], ["table", 186, 322, 45, 37],
          ["planter", 271, 403, 76, 45]],
        lights: [[158, 82, "#7be6ac"], [350, 78, "#76bdc7"], [540, 257, "#6fbee6"], [750, 399, "#8beebd"], [141, 346, "#b2daa3"]],
        guards: [[269, 173, "patrol", .5], [529, 173, "shooter", 1.6], [651, 335, "breacher", 2.3], [362, 280, "patrol", 2.9]],
        supplies: [[376, 195], [457, 405]],
      },
      ne: {
        title: "СИГНАЛЬНАЯ БАШНЯ", base: "#302d47",
        rooms: [
          [488, 49, 310, 183, "#4a3c59", "СИГНАЛЬНАЯ", [["s", 162], ["w", 87]]],
          [102, 286, 271, 174, "#374950", "ТРАНСФОРМАТОРНАЯ", [["n", 133], ["e", 68]]],
        ],
        lanes: [[56, 233, 787, 52], [400, 286, 104, 174]],
        props: [...layout.row("antenna", 143, 93, 85, 72, 2, 85),
          ...layout.station("console", 552, 68, 137, 30, "s", 2), ["rack", 718, 187, 59, 27, "n"],
          ...layout.row("turbine", 124, 311, 54, 68, 2, 90),
          ["rack", 656, 417, 155, 30, "n"], ["spools", 571, 395, 72, 52]],
        lights: [[228, 107, "#6ecde7"], [348, 116, "#e17ce6"], [518, 134, "#bc84f3"], [790, 106, "#9df2c9"], [156, 358, "#e5996e"], [627, 375, "#a783de"]],
        guards: [[126, 201, "patrol", 1.4], [431, 194, "gunner", 2.3], [702, 150, "shooter", 3], [207, 393, "breacher", -.7], [603, 317, "patrol", 1.1]],
        supplies: [[382, 202], [773, 335]],
      },
      se: {
        title: "ВЕНТИЛЯЦИОННЫЙ БЛОК", base: "#2b3c4e",
        rooms: [
          [56, 49, 277, 184, "#3d3d5d", "ШАХТЫ", [["s", 150], ["e", 93]]],
          [530, 257, 268, 144, "#294d59", "ВЕНТИЛЯЦИЯ", [["n", 115], ["w", 64], ["s", 205]]],
        ],
        lanes: [[56, 242, 445, 64], [375, 49, 80, 411], [455, 193, 388, 63]],
        props: [...layout.row("fan", 83, 68, 59, 60, 2, 50),
          ["fan", 709, 277, 59, 60], ["console", 548, 360, 57, 23, "n"],
          ["antenna", 525, 80, 94, 63], ["rack", 689, 63, 117, 34],
          ["rack", 75, 414, 123, 32, "n"], ...layout.row("crate", 207, 396, 53, 50, 2, 5)],
        lights: [[135, 80, "#7aa9ff"], [319, 202, "#6fc9f1"], [471, 115, "#e293c2"], [762, 246, "#73f1e7"], [260, 396, "#746fbb"]],
        guards: [[196, 187, "shooter", .7], [407, 185, "patrol", 2.6], [683, 305, "gunner", 2.9], [484, 373, "patrol", 1.2]],
        supplies: [[350, 255], [757, 416]],
      },
    },
  },
  {
    core: "ne", title: "ДВОР С БАССЕЙНОМ", connections: [[266, 86], [258, 96], [464, 88], [337, 104]], exit: ["sw", 126, 393],
    wings: {
      nw: {
        title: "НОМЕРА 201–204", base: "#453043",
        rooms: [
          [56, 49, 252, 175, "#592f53", "НОМЕР 201", [["s", 162], ["e", 103]]],
          [364, 49, 423, 175, "#3d5861", "НОМЕРА 202–204", [["w", 103], ["s", 157], ["e", 119]]],
          [56, 295, 355, 165, "#4b3b53", "КОМНАТА ОТДЫХА", [["n", 118], ["e", 88]]],
        ],
        // Short privacy partitions leave a continuous aisle at the foot of the beds.
        walls: [[480, 60, 8, 84], [585, 60, 8, 84]],
        lanes: [[56, 225, 787, 66], [420, 291, 88, 169], [308, 81, 56, 144], [380, 156, 390, 52]],
        props: [["bed", 78, 68, 52, 84], ["vending", 212, 68, 31, 47],
          ...layout.row("bed", 423, 68, 53, 84, 3, 52), ["sofa", 696, 68, 72, 25],
          ["lounge", 75, 317, 35, 91, "e"], ["table", 158, 358, 44, 35], ["planter", 340, 316, 44, 33],
          ["sofa", 600, 415, 120, 30, "n"], ["planter", 727, 402, 57, 43], ["table", 637, 355, 48, 34]],
        lights: [[176, 77, "#fa84b9"], [419, 77, "#8deae4"], [749, 88, "#f5a888"], [108, 304, "#ec8bb8"], [408, 393, "#c07bea"], [742, 351, "#f679a2"]],
        guards: [[177, 152, "shooter", 1.5], [608, 155, "patrol", 2.4], [692, 188, "breacher", 3.1], [236, 397, "patrol", -1.5], [571, 298, "shooter", 2.8]],
        supplies: [[332, 246], [786, 371]],
      },
      sw: {
        title: "ПАРКОВКА", base: "#303947",
        rooms: [
          [56, 298, 288, 162, "#594156", "ВЫЕЗД", [["n", 124], ["e", 70]]],
          [538, 49, 257, 176, "#3a3b54", "СУВЕНИРЫ", [["s", 109], ["w", 92]]],
        ],
        lanes: [[56, 230, 787, 64], [406, 49, 102, 181]],
        props: [["car", 104, 68, 158, 51], ["car", 104, 169, 158, 51], ...layout.row("car", 425, 364, 158, 51, 2, 62),
          ["vending", 598, 68, 29, 44], ["display", 633, 68, 142, 30],
          ["display", 745, 114, 29, 66, "w"], ["bar", 222, 316, 95, 20], ["planter", 270, 404, 45, 22]],
        markings: [["lane", 83, 56, 200, 77, "#a9c5cc"], ["lane", 83, 156, 200, 77, "#a9c5cc"],
          ["lane", 404, 351, 200, 77, "#a9c5cc"], ["lane", 624, 351, 200, 77, "#a9c5cc"]],
        lights: [[113, 90, "#e690ac"], [267, 234, "#fa9e80"], [611, 89, "#ef95bd"], [796, 346, "#84cfe1"], [114, 391, "#a3f3cb"]],
        guards: [[335, 120, "shooter", .7], [483, 211, "patrol", 2.4], [643, 173, "gunner", 2.5], [228, 390, "patrol", -.5], [655, 283, "breacher", .3]],
        supplies: [[378, 269], [783, 291]],
      },
      se: {
        title: "ПРАЧЕЧНАЯ И КУХНЯ", base: "#35404e",
        rooms: [
          [105, 101, 255, 155, "#2c5760", "ПРАЧЕЧНАЯ", [["e", 75], ["s", 119]]],
          [485, 248, 309, 172, "#574452", "КУХНЯ", [["n", 121], ["w", 86]]],
        ],
        lanes: [[56, 257, 424, 64], [361, 50, 114, 207], [475, 174, 368, 74]],
        props: [["laundry", 125, 119, 178, 27], ["table", 125, 180, 53, 41], ["rack", 310, 119, 31, 22],
          ["kitchen", 648, 266, 126, 27], ["kitchen", 745, 303, 29, 95, "w"], ["table", 643, 330, 55, 39],
          ["vending", 688, 63, 31, 47], ["sofa", 550, 63, 124, 26], ["rack", 93, 418, 141, 27, "n"],
          ["crate", 242, 402, 47, 43], ["planter", 728, 63, 45, 42]],
        lights: [[122, 95, "#77e3dd"], [342, 227, "#5dc0d2"], [622, 240, "#f7b172"], [777, 395, "#f788a8"], [174, 388, "#bb82c6"]],
        guards: [[224, 219, "breacher", -.7], [452, 152, "shooter", 1.5], [589, 338, "gunner", 2.8], [351, 371, "patrol", -2.7]],
        supplies: [[399, 303], [719, 321]],
      },
    },
  },
  {
    core: "se", title: "РЕМОНТНЫЕ ПУТИ", roomPattern: "concrete", connections: [[253, 96], [248, 96], [442, 104], [490, 104]], exit: ["nw", 131, 119],
    wings: {
      nw: {
        title: "ПУЛЬТ ПУТЕЙ", base: "#263c43",
        rooms: [
          [56, 49, 301, 191, "#324d52", "ДИСПЕТЧЕРСКАЯ", [["s", 158], ["e", 121]]],
          [516, 269, 285, 191, "#54473e", "СТРЕЛОЧНАЯ", [["w", 75], ["n", 147]]],
        ],
        lanes: [[56, 241, 420, 50], [476, 217, 367, 52], [357, 49, 114, 191], [390, 269, 104, 191]],
        props: [...layout.station("console", 187, 68, 142, 27, "s", 2), ["server", 75, 166, 42, 54],
          ["workbench", 536, 288, 84, 23], ["console", 755, 301, 27, 105, "w"],
          ["tram", 476, 157, 309, 54], ...layout.row("crate", 91, 396, 53, 49, 2, 6), ["spools", 215, 396, 67, 49]],
        markings: [["rail", 430, 153, 394, 63], ["hazard", 542, 246, 94, 7]],
        lights: [[184, 71, "#8ee5ba"], [306, 215, "#7dd9c0"], [606, 152, "#a5ebd6"], [796, 276, "#f2ae60"], [255, 359, "#67d0c3"]],
        guards: [[276, 159, "gunner", 2.4], [424, 269, "patrol", 2.9], [649, 347, "shooter", -.1], [298, 302, "breacher", 1.2], [756, 112, "patrol", 2.8]],
        supplies: [[377, 222], [734, 234]],
      },
      ne: {
        title: "СОРТИРОВОЧНАЯ", base: "#353b3c",
        rooms: [
          [104, 49, 250, 178, "#464657", "ТАБЕЛЬНАЯ", [["s", 139], ["e", 112]]],
          [550, 282, 247, 178, "#404a49", "ИНСТРУМЕНТАЛЬНАЯ", [["n", 117], ["w", 80]]],
        ],
        lanes: [[56, 237, 787, 45], [438, 282, 104, 178], [355, 49, 61, 188]],
        props: [["rack", 123, 68, 173, 25], ...layout.station("desk", 123, 102, 67, 27, "s"),
          ["spools", 705, 65, 73, 54], ["tram", 417, 180, 252, 50],
          ["workbench", 569, 300, 58, 27], ["workbench", 748, 302, 29, 100, "w"], ["crate", 569, 397, 36, 20],
          ["turbine", 287, 380, 75, 62], ...layout.row("crate", 123, 390, 56, 52, 2, 6)],
        markings: [["rail", 374, 176, 449, 59], ["hazard", 533, 265, 102, 7]],
        lights: [[145, 78, "#f6b36c"], [371, 165, "#c8a9e3"], [748, 209, "#81d8be"], [618, 290, "#faad6b"], [396, 409, "#72bdac"]],
        guards: [[259, 165, "shooter", 1.8], [482, 139, "breacher", 2.2], [665, 260, "gunner", 2.7], [663, 373, "patrol", 2.2], [260, 384, "patrol", -.8]],
        supplies: [[307, 271], [776, 246]],
      },
      sw: {
        title: "МОТОРНЫЙ ЦЕХ", base: "#322f40",
        rooms: [
          [56, 49, 327, 196, "#54473d", "ЭЛЕКТРОЦЕХ", [["s", 221], ["e", 110]]],
          [551, 295, 249, 165, "#344c4e", "КОМПРЕССОРЫ", [["n", 143], ["w", 70]]],
        ],
        lanes: [[56, 246, 787, 49], [385, 49, 60, 197], [429, 295, 74, 165]],
        props: [["turbine", 75, 68, 72, 75], ["workbench", 204, 68, 142, 30], ["rack", 75, 199, 84, 25, "n"],
          ["turbine", 605, 316, 52, 69], ["turbine", 730, 316, 52, 69],
          ["tram", 459, 166, 316, 52], ["car", 139, 347, 158, 56], ["crate", 365, 388, 52, 55]],
        markings: [["rail", 426, 162, 407, 60], ["hazard", 537, 257, 91, 7]],
        lights: [[161, 82, "#f4b376"], [352, 236, "#d08b67"], [542, 173, "#92daca"], [731, 285, "#79ddc8"], [195, 412, "#8f9cf5"]],
        guards: [[278, 177, "gunner", 2.0], [514, 122, "shooter", 1.2], [698, 251, "patrol", 2.3], [687, 367, "breacher", 1.8], [316, 386, "patrol", -.7]],
        supplies: [[440, 290], [314, 151]],
      },
    },
  },
];

const WING_DETAILS = [
  {
    nw: [["runner", 192, 220, 184, 28, "#823d70"], ["cable", 680, 280, 117, 18, "#ab74a8"]],
    ne: [["runner", 89, 269, 219, 35, "#773c6e"], ["cable", 323, 282, 109, 57, "#bd86b5"], ["grate", 615, 400, 55, 17, "#7b6983"]],
    sw: [["runner", 304, 267, 155, 48, "#7a3a63"], ["runner", 503, 192, 239, 34, "#713b63"], ["wet", 545, 251, 73, 15, "#9d638a"]],
    se: [["service", 101, 301, 177, 64, "#b790aa"], ["grate", 483, 293, 24, 97, "#766c94"], ["cable", 408, 151, 158, 18, "#8d7daa"]],
  },
  {
    nw: [["cable", 89, 251, 269, 36, "#6aabad"], ["grate", 546, 171, 33, 76, "#6c809d"], ["service", 456, 352, 88, 59, "#719ba0"]],
    ne: [["cable", 381, 199, 157, 36, "#7896b3"], ["grate", 741, 369, 64, 13, "#786f92"]],
    sw: [["cable", 86, 204, 129, 70, "#7a92ab"], ["service", 362, 250, 140, 55, "#a59ab4"], ["grate", 693, 394, 42, 18, "#767d9d"]],
    se: [["cable", 114, 267, 182, 38, "#82c5c6"], ["grate", 412, 344, 62, 18, "#7d89a6"], ["service", 590, 173, 100, 62, "#969bb4"]],
  },
  {
    nw: [["runner", 253, 256, 169, 45, "#476d68"], ["wet", 638, 186, 128, 24, "#83b6a1"], ["roof", 610, 92, 102, 102, "#84b8a1"]],
    ne: [["roof", 536, 291, 98, 98, "#ae8daa"], ["cable", 243, 181, 149, 49, "#83a9bf"], ["grate", 756, 266, 47, 19, "#8c7c97"]],
    sw: [["cable", 368, 341, 145, 22, "#a2839b"], ["grate", 243, 257, 36, 44, "#c77fb3"]],
    se: [["roof", 386, 237, 105, 103, "#87aebc"], ["grate", 716, 201, 60, 16, "#75839f"], ["cable", 106, 291, 147, 53, "#8499bb"]],
  },
  {
    nw: [["runner", 94, 247, 363, 27, "#8c5468"], ["wet", 552, 281, 132, 28, "#c07894"], ["runner", 516, 310, 156, 35, "#7a4b67"]],
    ne: [["wet", 276, 255, 104, 18, "#90cace"], ["runner", 285, 397, 56, 49, "#6b445b"], ["wet", 614, 337, 50, 29, "#b37b9b"]],
    sw: [["wet", 341, 299, 64, 62, "#81aebe"], ["wet", 637, 260, 137, 37, "#9b85ad"], ["grate", 313, 184, 65, 17, "#7b8fa6"], ["service", 443, 91, 77, 65, "#b7a3a6"]],
    se: [["runner", 105, 270, 245, 35, "#508180"], ["grate", 369, 369, 84, 19, "#8c8aa4"], ["wet", 619, 161, 130, 23, "#ae8aab"]],
  },
  {
    nw: [["service", 92, 287, 155, 55, "#c3ae77"], ["cable", 339, 236, 168, 46, "#7cb0b0"], ["grate", 658, 96, 95, 19, "#70868f"]],
    ne: [["service", 242, 274, 194, 50, "#c8ac72"], ["grate", 676, 258, 107, 12, "#879797"], ["cable", 477, 354, 72, 53, "#87b2a1"]],
    sw: [["service", 107, 266, 238, 56, "#b4a779"], ["cable", 418, 374, 110, 31, "#8ebab3"], ["grate", 777, 246, 40, 13, "#7a9ba7"]],
    se: [["grate", 364, 324, 58, 15, "#778f98"], ["service", 597, 259, 123, 51, "#bc9a65"]],
  },
];

const CORE_SIGNS = ["ПОСЛЕДНИЙ СЕТ", "ВНЕШНЯЯ СВЯЗЬ", "ДОСТУП НА КРЫШУ", "МОТЕЛЬ СПЕКТР", "СМЕНА 07"];

const ANNEXES = [
  { title: "ЗАДНИЙ ДВОР", rooms: ["АРХИВ КЛУБА", "ГАРАЖ"], floor: "#38273e", room: "#53374a", light: "#ff71bb", role: "shooter",
    props: [["rack", 84, 68, 212, 28], ["rack", 83, 215, 48, 28, "n"], ["crate", 225, 203, 41, 40],
      ["booth", 31, 335, 98, 54], ["vending", 264, 325, 33, 54], ["speaker", 247, 554, 45, 50],
      ["workbench", 90, 836, 130, 26, "n"], ["spools", 218, 711, 51, 42], ["rack", 82, 709, 50, 25]] },
  { title: "ТЕХНИЧЕСКИЙ БЛОК", rooms: ["СЕРВЕРЫ", "РЕЗЕРВ"], floor: "#283b4d", room: "#34516a", light: "#75ddea", role: "breacher",
    northGate: 132, props: [...layout.row("server", 128, 68, 34, 104, 2, 59),
      ["server", 27, 342, 39, 101], ["server", 121, 342, 39, 101], ["fan", 234, 527, 63, 65],
      ...layout.station("console", 115, 837, 135, 27, "n", 2), ["server", 226, 709, 38, 70], ["rack", 82, 709, 50, 25]] },
  { title: "СЕРВИСНАЯ БАШНЯ", rooms: ["МАСТЕРСКАЯ", "ТЕПЛИЦА"], floor: "#293d43", room: "#3d5150", light: "#91e2ba", role: "gunner",
    props: [["workbench", 90, 68, 204, 27], ["spools", 216, 205, 51, 37], ["crate", 85, 206, 44, 37],
      ["fan", 28, 341, 64, 64], ["turbine", 208, 453, 77, 77], ["rack", 26, 520, 27, 92, "e"],
      ["planter", 86, 709, 45, 42], ["planter", 218, 709, 45, 42], ["planter", 106, 832, 136, 28]] },
  { title: "ЗАДНИЕ НОМЕРА", rooms: ["СЛУЖБА УБОРКИ", "СТОЯНКА"], floor: "#423044", room: "#654352", light: "#fa9da2", role: "breacher",
    northGate: 223, props: [["laundry", 83, 68, 212, 29], ["table", 218, 203, 50, 37], ["rack", 80, 203, 53, 28, "n"],
      ["vending", 27, 332, 32, 44], ["sofa", 26, 414, 30, 122, "e"], ["table", 92, 453, 43, 46], ["planter", 256, 545, 45, 45],
      ["car", 93, 820, 166, 45], ["planter", 217, 710, 48, 43]] },
  { title: "ДИСПЕТЧЕРСКИЙ БЛОК", rooms: ["ЗАПАСНЫЕ ЧАСТИ", "ПУЛЬТ УПРАВЛЕНИЯ"], floor: "#303a42", room: "#48505a", light: "#edca84", role: "gunner",
    props: [["rack", 87, 68, 206, 27], ["crate", 83, 205, 44, 37], ["spools", 220, 205, 46, 37],
      ["workbench", 24, 334, 30, 165, "e"], ["spools", 65, 341, 54, 51], ["crate", 246, 538, 52, 50],
      ...layout.station("console", 115, 837, 135, 27, "n", 2), ["rack", 82, 709, 50, 25], ["server", 240, 709, 32, 70]] },
];

const shiftedRects = (entries, dx, dy) => entries.map(([x, y, ...rest]) => [x + dx, y + dy, ...rest]);
const shiftedProps = (entries, dx, dy) => entries.map(([kind, x, y, ...rest]) => [kind, x + dx, y + dy, ...rest]);

function splitWall(start, end, center, opening) {
  const before = center - opening / 2;
  const after = center + opening / 2;
  return [[start, before - start], [after, end - after]].filter(([, length]) => length > 0);
}

function addRoom(area, x, y, w, h, portals, variant) {
  const thickness = 11;
  for (const [side, horizontal, fixed, start, size] of [
    ["n", true, y, x, w], ["s", true, y + h - thickness, x, w],
    ["w", false, x, y + thickness, h - thickness * 2],
    ["e", false, x + w - thickness, y + thickness, h - thickness * 2],
  ]) {
    const door = portals.find(([edge]) => edge === side);
    const center = door ? (horizontal ? x : y) + door[1] : 0;
    const segments = door ? splitWall(start, start + size, center, door[2] ?? 64) : [[start, size]];
    for (const [offset, length] of segments) {
      area.walls.push(horizontal ? [offset, fixed, length, thickness] : [fixed, offset, thickness, length]);
    }
    if (!door) continue;
    const opening = door[2] ?? 64;
    const index = portals.indexOf(door);
    const kind = index === 0 ? "door" : index === 1 && variant % 2 === 0 ? "glass" : null;
    const cut = center - opening / 2;
    area.passages.push(horizontal ? [cut, fixed, opening, thickness, kind] : [fixed, cut, thickness, opening, kind]);
  }
}

function addServiceAnnex(area, index) {
  const data = ANNEXES[index];
  const x = ANNEX_LEFT;
  area.titles.annex = data.title;
  area.floor.push([x + 12, 49, ANNEX_WIDTH - 12, 873, data.floor, "concrete"]);
  // Two entrances from the eastern halls allow a pincer route through the annex.
  let start = WORLD_FACE.top;
  for (const [y, kind] of [[data.northGate ?? 192, "door"], [653, null]]) {
    area.walls.push([x, start, 12, y - start]);
    area.passages.push([x, y, 12, 96, kind]);
    area.markings.push(["hazard", x + 1, y, 10, 96]);
    start = y + 96;
  }
  area.walls.push([x, start, 12, WORLD_FACE.bottom - start]);
  area.lanes.push([x + 12, 130, 51, 194], [x + 160, 264, 48, 426], [x + 12, 624, 51, 205]);
  const rooms = [
    [x + 63, 49, 257, 215, [["w", 121], ["s", 112]]],
    [x + 63, 690, 257, 192, [["w", 96], ["n", 112]]],
  ];
  for (const [roomIndex, [left, top, width, height, portals]] of rooms.entries()) {
    area.floor.push([left, top, width, height, data.room, "carpet"]);
    addRoom(area, left, top, width, height, portals, roomIndex);
    area.markings.push(["label", left + 112, top + (roomIndex ? 91 : 145), data.rooms[roomIndex], data.light]);
  }
  area.props.push(...shiftedProps(data.props, x, 0));
  area.markings.push(...shiftedProps([
    ["runner", 53, 300, 240, 24, data.light], ["service", 125, 395, 165, 60, "#8c7e9f"],
    ["runner", 58, 630, 235, 25, data.light], ["neon", 173, 292, data.title, data.light],
  ], x, 0));
  area.lights.push(...shiftedRects([
    [172, 82, data.light], [267, 229, data.light], [95, 323, data.light],
    [240, 440, "#9876e8"], [74, 576, data.light], [263, 692, data.light], [172, 865, "#8accdf"],
  ], x, 0));
  area.guards.push(...shiftedRects([
    [109, 164, "shooter", 3.04], [176, 222, "patrol", 1.65],
    [185, 390, data.role, -1.65], [242, 620, "patrol", 2.4],
    [173, 787, index % 2 ? "breacher" : "shooter", -1.6],
  ], x, 0));
  area.supplies.push([x + 202, 169], [x + 95, 789]);
}

function assembleSector(coreZone, expansion, details, index) {
  const { core, connections: [north, south, west, east], exit: [exitWing, exitX, exitY] } = expansion;
  const [coreX, coreY] = WING_OFFSETS[core];
  const [exitDX, exitDY] = WING_OFFSETS[exitWing];
  const seamWidth = WING_WIDTH + 56 - 843;
  const seamHeight = WING_HEIGHT + 49 - 460;
  const area = {
    ...coreZone,
    start: [coreZone.start[0] + coreX, coreZone.start[1] + coreY],
    exit: [exitX + exitDX, exitY + exitDY],
    floor: [],
    walls: [...WORLD_EDGE, [843, 460, seamWidth, seamHeight]],
    props: [],
    markings: [],
    lights: [],
    guards: [],
    supplies: [],
    passages: shiftedRects(coreZone.passages, coreX, coreY),
    lanes: [],
    titles: {},
  };
  for (const [[center, opening], offset] of [[north, 0], [south, WING_HEIGHT]]) {
    for (const [y, h] of splitWall(49, 460, center, opening)) area.walls.push([843, offset + y, seamWidth, h]);
    const start = offset + center - opening / 2;
    area.passages.push([843, start, seamWidth, opening]);
    area.markings.push(["hazard", 847, start + 1, seamWidth - 8, 5], ["hazard", 847, start + opening - 6, seamWidth - 8, 5]);
  }
  for (const [[center, opening], offset] of [[west, 0], [east, WING_WIDTH]]) {
    for (const [x, w] of splitWall(56, 843, center, opening)) area.walls.push([offset + x, 460, w, seamHeight]);
    const start = offset + center - opening / 2;
    area.passages.push([start, 460, opening, seamHeight]);
    area.markings.push(["hazard", start + 2, 479, opening - 4, 8]);
  }
  for (const [key, [dx, dy]] of Object.entries(WING_OFFSETS)) {
    const original = key === core;
    const wing = original ? coreZone : expansion.wings[key];
    area.titles[key] = original ? expansion.title : wing.title;
    area.floor.push([56 + dx, 49 + dy, 787, 411, wing.base ?? "#30273d", "concrete"]);
    for (const [roomIndex, [x, y, w, h, color, label, doors]] of (wing.rooms ?? []).entries()) {
      area.floor.push([x + dx, y + dy, w, h, color, expansion.roomPattern ?? "carpet"]);
      addRoom(area, x + dx, y + dy, w, h, doors, roomIndex + index);
      area.markings.push(["label", x + dx + w / 2, y + dy + h - 30, label, "#e0d1d6"]);
    }
    for (const name of ["floor", "walls", "lanes", "lights", "guards", "supplies"]) {
      area[name].push(...shiftedRects(wing[name] ?? [], dx, dy));
    }
    area.props.push(...shiftedProps(wing.props, dx, dy));
    area.markings.push(...shiftedProps([...details[key], ...(wing.markings ?? [])], dx, dy));
    area.markings.push(["neon", dx + (dy ? 189 : 449), dy ? 488 : 45, original ? CORE_SIGNS[index] : area.titles[key], wing.lights[0][2]]);
  }
  addServiceAnnex(area, index);
  return layout.finish(area);
}

const ZONES = zoneSource.map((zone, index) => assembleSector(zone, EXPANSIONS[index], WING_DETAILS[index], index));
if (typeof module !== "undefined" && module.exports) module.exports = { ZONES, WORLD_WIDTH, WORLD_HEIGHT, WORLD_FACE, WING_WIDTH, WING_HEIGHT, ANNEX_LEFT };
