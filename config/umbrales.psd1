# Umbrales de las alertas del inventario.
# Cambia estos valores para adaptarlos a tu entorno.
@{
    # Porcentaje de espacio libre en disco
    DiscoCriticoPct = 10
    DiscoAvisoPct   = 20

    # Las particiones mas pequenas que esto no se revisan
    # (por ejemplo, particiones de recuperacion o de drivers del fabricante)
    IgnorarDiscosMenoresDeGB = 10

    # RAM minima recomendada en GB
    RamMinimaGB = 8

    # Dias sin reiniciar a partir de los cuales se avisa
    DiasSinReiniciar = 30

    # Sistemas operativos sin soporte de Microsoft
    SistemasSinSoporte = @('Windows 7', 'Windows 8', 'Windows 10')
}