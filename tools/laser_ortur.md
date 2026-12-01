# Laser_Ortur

>**SAFETY FIRST!**
>
> Излучение лазера опасно для глаз. Дым от лазера опасен для легких.
>

# Параметры
Лазер состоит из каркаса и головы.
Модель каркаса: Ortur Laser Master 2 Pro S2 Laser (OLM2PROS2):
https://www.orturlaser.com/products/ortur-laser-master-2-lm2-pro-s2?variant=45106052759733
https://orturtech.com/pages/olm2-s2-support
- Рабочая область 400*400mm
- Питание: 24V 2A
- Скорость до 15,000mm/min

Модель головы:LU2-4-SF-YRR (Short focus)
https://www.orturlaser.com/products/ortur-5w-laser-module-lu2-4-sf
- 450 ± 5 нм
- 5500 мВт
- Размер точки: 0.12 x 0.15 mm
- Фиксированный фокус
- Питание: 24V 2A

# Софт
Приемлемые варианты:
1) LaserGRBL - https://lasergrbl.com/ - FOSS, Win/Wine. Простой, понятный, юзабельный. Малоффункциональный. Почти не имеет встроенного редактора для резки.
2) LightBurn - https://lightburnsoftware.com/ - ~$10/free trial/rutracker. Вероятно стоит своих денег. Скорее всего имеет больше возможностей чем можно себе представить.  Плохо работает на 1366x768 экране.
Неприемлемые варианты:
3) VisiCut - слишком простая программа чтобы от нее был толк. 
4) https://cam.openbuilds.com/ от https://software.openbuilds.com/ не поддерживает нашу голову.

# Что нельзя резать
1) Металлы. Особенно медь. Медь отражает луч и может повредить голову. Не засовывай медь под лазер если не понимаешь что делаешь!
2) PVC и кожа, дубленая хромом. Потому что дым ядовит.

## Rayforge и лейблы SIMBOL

На ноутбуке **HP с наклейкой Laser** уже настроены Rayforge и подключение к этому станку.

[Инструкция Rayforge, профиль станка и SVG для панели SIMBOL 4 × 4](/Tools/Laser_Ortur/Rayforge).
