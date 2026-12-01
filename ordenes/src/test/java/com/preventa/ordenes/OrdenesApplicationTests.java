package com.preventa.ordenes;

import static org.assertj.core.api.Assertions.*;
import static org.mockito.Mockito.*;
import com.preventa.ordenes.client.MicroservicesClient;
import com.preventa.ordenes.dto.OrdenDto.Solicitud;
import com.preventa.ordenes.exception.ApiException;
import com.preventa.ordenes.model.Orden.Estado;
import com.preventa.ordenes.repository.CompraPendienteRepository;
import com.preventa.ordenes.service.OrdenService;
import java.math.BigDecimal;
import java.time.Instant;
import java.util.concurrent.*;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.context.bean.override.mockito.MockitoBean;

@SpringBootTest
@ActiveProfiles("test")
class OrdenesApplicationTests {
  @Autowired OrdenService ordenes;
  @Autowired CompraPendienteRepository trabajos;
  @MockitoBean MicroservicesClient remoto;

  @Test
  void dosSolicitudesConcurrentesCompartenOrdenYTrabajoRecuperable() throws Exception {
    var inicio = new CyclicBarrier(2);
    when(remoto.evento(3)).thenAnswer(call -> {
      inicio.await(10, TimeUnit.SECONDS);
      return new MicroservicesClient.Evento(3L, 7, BigDecimal.TEN, true);
    });
    var solicitud = new Solicitud(3L, 2, "clave-concurrente");
    long id;
    try (var executor = Executors.newVirtualThreadPerTaskExecutor()) {
      var uno = executor.submit(() -> ordenes.crear(18, solicitud));
      var dos = executor.submit(() -> ordenes.crear(18, solicitud));
      id = uno.get(20, TimeUnit.SECONDS).id();
      assertThat(dos.get(20, TimeUnit.SECONDS).id()).isEqualTo(id);
    }
    assertThatThrownBy(() -> ordenes.crear(18, new Solicitud(3L, 1, "clave-concurrente")))
        .isInstanceOf(ApiException.class);
    var ahora = Instant.now().plusSeconds(1);
    assertThat(trabajos.reclamar(id, "replica-A", ahora, ahora.plusSeconds(90))).isOne();
    assertThat(trabajos.reclamar(id, "replica-B", ahora, ahora.plusSeconds(90))).isZero();
    var despues = ahora.plusSeconds(91);
    assertThat(trabajos.reclamar(id, "replica-B", despues, despues.plusSeconds(90))).isOne();
    assertThat(trabajos.confirmar(id, "replica-A")).isZero();
    assertThat(trabajos.confirmar(id, "replica-B")).isOne();
  }

  @Test
  void unFalloDeEmisionDejaLaOrdenListaParaReintento() {
    when(remoto.evento(5)).thenReturn(new MicroservicesClient.Evento(5L, 4, BigDecimal.TEN, true));
    long id = ordenes.crear(10, new Solicitud(5L, 2, "recuperar")).id();
    doThrow(new IllegalStateException("Tickets no disponible")).doNothing()
        .when(remoto).generar(id, 10, 5, 2);
    assertThatThrownBy(() -> ordenes.procesarEntrega(id)).isInstanceOf(IllegalStateException.class);
    assertThat(ordenes.get(id).estado()).isEqualTo(Estado.PENDIENTE);
    assertThat(ordenes.procesarEntrega(id).estado()).isEqualTo(Estado.CONFIRMADA);
    assertThat(ordenes.procesarEntrega(id).estado()).isEqualTo(Estado.CONFIRMADA);
    verify(remoto, times(2)).generar(id, 10, 5, 2);
    ordenes.cancelar(id);
    assertThat(ordenes.procesarEntrega(id).estado()).isEqualTo(Estado.CANCELADA);
    verify(remoto, times(2)).reservar(5, id, 2);
  }
}
