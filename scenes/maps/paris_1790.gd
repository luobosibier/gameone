extends RefCounted
## 根据巴黎市历史图书馆藏 1790 年分区图描绘。保留税墙、塞纳河与部分街区分界。
## 四个可操作区为游戏分区，详见 CREDITS.md。

const DISTRICTS := {
	"paris_tuileries": [
		Vector2(143, 673), Vector2(112, 662), Vector2(122, 628), Vector2(139, 591), Vector2(153, 538),
		Vector2(156, 491), Vector2(146, 479), Vector2(146, 433), Vector2(144, 425), Vector2(153, 380),
		Vector2(162, 376), Vector2(198, 369), Vector2(222, 353), Vector2(253, 305), Vector2(304, 237),
		Vector2(325, 215), Vector2(411, 214), Vector2(454, 186), Vector2(493, 166), Vector2(517, 147),
		Vector2(607, 118), Vector2(625, 236), Vector2(628, 329), Vector2(632, 391), Vector2(640, 451),
		Vector2(646, 516), Vector2(646, 538), Vector2(607, 540), Vector2(583, 544), Vector2(542, 547),
		Vector2(485, 546), Vector2(418, 542), Vector2(367, 542), Vector2(351, 544), Vector2(312, 560),
		Vector2(230, 595), Vector2(190, 616), Vector2(169, 635), Vector2(152, 658),
	],
	"paris_commune": [
		Vector2(607, 118), Vector2(642, 120), Vector2(660, 117), Vector2(678, 120), Vector2(711, 129),
		Vector2(732, 163), Vector2(816, 183), Vector2(840, 197), Vector2(884, 237), Vector2(898, 255),
		Vector2(856, 293), Vector2(814, 333), Vector2(796, 361), Vector2(822, 419), Vector2(847, 461),
		Vector2(875, 486), Vector2(865, 496), Vector2(878, 568), Vector2(878, 602), Vector2(878, 613),
		Vector2(852, 596), Vector2(828, 579), Vector2(799, 564), Vector2(761, 552), Vector2(711, 537),
		Vector2(669, 535), Vector2(646, 538), Vector2(646, 516), Vector2(640, 451), Vector2(632, 391),
		Vector2(628, 329), Vector2(625, 236),
	],
	"paris_saint_antoine": [
		Vector2(898, 255), Vector2(958, 279), Vector2(995, 316), Vector2(1010, 304), Vector2(1048, 332),
		Vector2(1069, 359), Vector2(1112, 406), Vector2(1142, 445), Vector2(1143, 454), Vector2(1172, 481),
		Vector2(1176, 540), Vector2(1154, 578), Vector2(1118, 603), Vector2(1116, 611), Vector2(1030, 636),
		Vector2(1001, 689), Vector2(976, 668), Vector2(946, 646), Vector2(909, 628), Vector2(878, 613),
		Vector2(878, 602), Vector2(878, 568), Vector2(865, 496), Vector2(875, 486), Vector2(847, 461),
		Vector2(822, 419), Vector2(796, 361), Vector2(814, 333), Vector2(856, 293),
	],
	"paris_saint_germain": [
		Vector2(1001, 689), Vector2(958, 668), Vector2(954, 685), Vector2(932, 715), Vector2(935, 722),
		Vector2(915, 747), Vector2(905, 755), Vector2(869, 723), Vector2(860, 842), Vector2(865, 850),
		Vector2(860, 859), Vector2(853, 860), Vector2(802, 903), Vector2(639, 904), Vector2(590, 838),
		Vector2(503, 836), Vector2(440, 865), Vector2(394, 828), Vector2(292, 805), Vector2(236, 804),
		Vector2(146, 742), Vector2(160, 706), Vector2(143, 673), Vector2(152, 658), Vector2(169, 635),
		Vector2(190, 616), Vector2(230, 595), Vector2(312, 560), Vector2(351, 544), Vector2(367, 542),
		Vector2(418, 542), Vector2(485, 546), Vector2(542, 547), Vector2(583, 544), Vector2(607, 540),
		Vector2(646, 538), Vector2(669, 535), Vector2(711, 537), Vector2(761, 552), Vector2(799, 564),
		Vector2(828, 579), Vector2(852, 596), Vector2(878, 613), Vector2(909, 628), Vector2(946, 646),
		Vector2(976, 668),
	],
}

const SEINE := [
	Vector2(143, 673), Vector2(152, 658), Vector2(169, 635), Vector2(190, 616), Vector2(230, 595),
	Vector2(312, 560), Vector2(351, 544), Vector2(367, 542), Vector2(418, 542), Vector2(485, 546),
	Vector2(542, 547), Vector2(583, 544), Vector2(607, 540), Vector2(646, 538), Vector2(669, 535),
	Vector2(711, 537), Vector2(761, 552), Vector2(799, 564), Vector2(828, 579), Vector2(852, 596),
	Vector2(878, 613), Vector2(909, 628), Vector2(946, 646), Vector2(976, 668), Vector2(1001, 689),
]
