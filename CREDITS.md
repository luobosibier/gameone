# 《热月前夜》地图、人物与音乐来源

## 法国图

以 1789 年欧洲本土及科西嘉为范围。将 [Atlas d’Ancien Régime 的省界数据](https://github.com/t-fressin/atlas-ancien-regime/blob/main/donnees/provinces/provinces_1789.geojson) 转为 Lambert-93 平面坐标，按游戏六区合并、简化共边并概化小岛和飞地。六个区域是玩法分组，科西嘉计入东南。后续战争不改变图上的国界。河流取自 [Natural Earth 1:10m](https://www.naturalearthdata.com/downloads/10m-physical-vectors/10m-rivers-lake-centerlines/) 公有领域数据。

地图数据文件 `scenes/maps/france_1789.gd` 及使用其范围着色的地形图 `assets/maps/relief.jpg` 按 [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/) 提供。以下为原数据方的署名与加工记录。

« Atlas d'Ancien Régime (https://github.com/t-fressin/atlas-ancien-regime), d'après Milenioscuro, *France location map-Provinces 1789.svg* (sur le fond *France location map-Departements 1790.svg* de Sémhur) et cartes *… in France (1789).svg*, Wikimedia Commons (CC BY-SA 4.0) ; étendue du royaume et généralités (complément par voisinage) : V. Gay, P. E. Gobbi et M. Goñi, *Bailliages in 1789 France*, d'après A. Brette (1904), doi:10.7910/DVN/T8UXHK (CC BY 4.0) ; fond communal : IGN, ADMIN EXPRESS COG CARTO, dernière édition téléchargée le 30 octobre 2026 (Licence Ouverte 2.0) ; territoires aujourd'hui hors de France : LVermGeo Rheinland-Pfalz, Gemarkungen, dl-de/by-2-0 ; © GeoBasis DE/LVGL-SL (2026), dl-de/by-2-0 ; SPF Finances, plan parcellaire cadastral (divisions cadastrales), licence plan open data ; ©swisstopo, swissBOUNDARIES3D. » L'auteur et la page de chaque carte source sont dans la propriété `source` de chaque entité et dans `sources/commons_entites.json`.

Modifications apportées aux sources : extraction des tracés, calage géographique, rattachement aux communes actuelles, réunion par entité, noms francisés (voir `docs/methode.md`) ; corrections sourcées commune par commune (`sources/corrections.json`, `docs/corrections.md`), dont une entité absente des cartes de Commons, la province du Clermontois (version 1.0.3), formée par les seules corrections sur sources du domaine public.

### 地形

按 [Mapzen Terrain Tiles](https://registry.opendata.aws/terrain-tiles/) 的 GeoTIFF 高程及海深数据重新投影，生成分层设色与多尺度地形晕渲。植被风格纹理仅作装饰，地形高程和海深使用现代数据。[数据提供方及许可说明](https://github.com/tilezen/joerd/blob/master/docs/attribution.md)。

* Mapzen
* Europe terrain data produced using Copernicus data and information funded by the European Union - EU-DEM layers.
* Global ETOPO1 terrain data U.S. National Oceanic and Atmospheric Administration.
* United States 3DEP (formerly NED) and global GMTED2010 and SRTM terrain data courtesy of the U.S. Geological Survey.
* United Kingdom terrain data © Environment Agency copyright and/or database right 2015. All rights reserved.
* Austria terrain data © offene Daten Österreichs – Digitales Geländemodell (DGM) Österreich.

## 巴黎图

巴黎市历史图书馆（Bibliothèque historique de la Ville de Paris）藏 [Paris divisé en quarante-huit sections et six tribunaux](https://commons.wikimedia.org/wiki/File:Paris_divis%C3%A9_en_quarante-huit_sections_et_six_tribunaux._D%C3%A9cret_de_l%27Assembl%C3%A9e_nationale_du_22_juin_1790_-_BHVP.jpg)，据 1790 年 6 月 22 日法令所示分区的复刻图，公有领域。保留原图缩略版，以画面中的城界与塞纳河描绘可点击轮廓。游戏四区为概括分组，历史上的 48 个区仍可在底图中查看。

## 代表人物

下列历史作品均取自 Wikimedia Commons 的公有领域馆藏图。游戏在显示时裁取头像。介绍是对派别在革命期间立场的概述，所选人物代表相应政治倾向。

* [路易十六](https://commons.wikimedia.org/wiki/File:Louis_XVI_painting_by_Joseph-Siffred_Duplessis_%28d%C3%A9tail%29_Versailles.jpg)，Joseph-Siffred Duplessis，凡尔赛宫藏。
* [拉法耶特](https://commons.wikimedia.org/wiki/File:Gilbert_du_Motier_Marquis_de_Lafayette.PNG)，Joseph-Désiré Court，1834 年。
* [布里索](https://commons.wikimedia.org/wiki/File:Portret_van_Jacques_Pierre_Brissot%2C_RP-P-1910-5580.jpg)，N. F. Maviez 据 François Bonneville 的画作刻制，荷兰国立博物馆 RP-P-1910-5580。
* [罗伯斯庇尔](https://commons.wikimedia.org/wiki/File:Robespierre_crop.jpg)，佚名，约 1790 年。
* [埃贝尔](https://commons.wikimedia.org/wiki/File:Jacques_Ren%C3%A9_H%C3%A9bert.JPG)，Edme Bovinet。

## 音乐

保留原版 Ogg Vorbis 文件。游戏播放时调节相对音量，各录音按以下许可单独提供。

* [《马赛曲》La Marseillaise](https://commons.wikimedia.org/wiki/File:La_Marseillaise.ogg)，Claude Joseph Rouget de Lisle，美国海军军乐团（United States Navy Band）演奏，公有领域。
* [《出征歌》Le Chant du départ](https://commons.wikimedia.org/wiki/File:Le_Chant_du_d%C3%A9part_%28official_instrumental%29.ogg)，Étienne Nicolas Méhul 作曲，Archduke of Columbia 提供的器乐版，[CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)。
* [《一切都会好》Ah ! ça ira](https://commons.wikimedia.org/wiki/File:Ah!_%C3%A7a_ira.ogg)，Actormusicus 使用 MuseScore 制作，[CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/)。

## 革命纪事

事件插图来自 Wikimedia Commons 标注为公有领域的历史作品。插图有时呈现同一历史环境中的相关场景，图下标注原画题材。既有地图、版画和人物肖像沿用上方来源，测量图的两段线连接主要城市，仅示意分工。钟声为多组衰减正弦波合成的原创音效，纸张纹理由着色器实时绘制。

* [让-皮埃尔·惠埃尔《攻占巴士底狱》](https://commons.wikimedia.org/wiki/File:Prise_de_la_Bastille.jpg)
* [雅克-路易·大卫《网球场宣誓》](https://commons.wikimedia.org/wiki/File:Le_Serment_du_Jeu_de_paume.jpg)
* [奥拉斯·韦尔内《瓦尔密战役》](https://commons.wikimedia.org/wiki/File:Valmy_Battle_painting.jpg)
* [夏尔·泰弗南《全国结盟节》](https://commons.wikimedia.org/wiki/File:Charles_Th%C3%A9venin_-_La_F%C3%AAte_de_la_F%C3%A9d%C3%A9ration.jpg)
* [《妇女向凡尔赛进军》版画，法国国家档案馆](https://commons.wikimedia.org/wiki/File:Gravure_Mouvement_des_femmes_sur_Versailles_-_Archives_nationales_%28France%29.jpg)
* [1792 年五十里弗尔指券](https://commons.wikimedia.org/wiki/File:Assignat_de_cinquante_livres_1792.jpg)
* [马术厅中的立法议会，1792 年 8 月 10 日](https://commons.wikimedia.org/wiki/File:Salle_du_Man%C3%A8ge_1.jpg)
* [雅克-路易·大卫《拉瓦锡夫妇》](https://commons.wikimedia.org/wiki/File:David_-_Portrait_of_Monsieur_Lavoisier_and_His_Wife.jpg)

历史背景与本局结果分开呈现。以下资料供延伸阅读。

* [法国国民议会的革命史专题](https://www.assemblee-nationale.fr/dyn/histoire-et-patrimoine/revolution-francaise)与[恐怖时期](https://www.assemblee-nationale.fr/dyn/histoire-et-patrimoine/revolution-francaise/la-terreur)。
* [乔治梅森大学法国革命史资料库的战争与抵抗专题](https://revolution.chnm.org/exhibits/show/liberty--equality--fraternity/war-terror-and-resistance/)和[基伯龙之战](https://histoire-image.org/etudes/combats-quiberon)。
* [法国工艺博物馆的公制史](https://www.arts-et-metiers.net/sites/arts-et-metiers/files/2021-10/field_media_document-419-pj_systeme_metrique.pdf)及[革命时期的科学家与技术人员](https://www.arts-et-metiers.net/sites/arts-et-metiers/files/2021-10/field_media_document-365-pj_savants_revolution.pdf)。
* [巴黎天文台的子午线测量史](https://observatoiredeparis.psl.eu/IMG/article_PDF/Le-mtre-mesure-rpublicaine_a2988.pdf)、[法国档案局的米制长度确定史](https://francearchives.gouv.fr/pages_histoire/39436)和[国际计量局的国际单位制手册](https://www.bipm.org/documents/20126/41483022/SI-Brochure-9-EN.pdf/2d2b50bf-f2b4-9661-f402-5f9d66e4b507?download=true&version=1.10#page=90)。
* [圣安德鲁斯大学数学史档案中的蒙日](https://mathshistory.st-andrews.ac.uk/Biographies/Monge/)和[法国国家自然历史博物馆的拉马克专题](https://www.mnhn.fr/index.php/fr/lamarck-ou-la-conscience-environnementale)。
