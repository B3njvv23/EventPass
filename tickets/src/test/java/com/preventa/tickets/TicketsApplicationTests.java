package com.preventa.tickets;

import static org.assertj.core.api.Assertions.*;
import com.preventa.tickets.dto.TicketDto.*;
import com.preventa.tickets.exception.ApiException;
import com.preventa.tickets.service.TicketService;
import java.util.List;
import java.util.concurrent.*;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.test.context.ActiveProfiles;

@SpringBootTest
@ActiveProfiles("test")
class TicketsApplicationTests {
  @Autowired TicketService tickets;

  @Test
  void dosEntregasYDosLectoresNoDuplicanLaEmisionNiElIngreso() throws Exception {
    var compra = new Generacion(7L, 10L, 4L, 2);
    var lotes = enParalelo(() -> tickets.generar(compra));
    assertThat(lotes.get(0)).extracting(Respuesta::codigo)
        .containsExactlyInAnyOrderElementsOf(lotes.get(1).stream().map(Respuesta::codigo).toList());
    assertThat(lotes.get(0)).hasSize(2).allMatch(t -> t.id() != null);
    var entrada = new Validacion(lotes.get(0).get(0).codigo(), 4L);
    assertThat(enParalelo(() -> {
      try {
        tickets.validar(entrada, 1);
        return true;
      } catch (ApiException conflicto) {
        return false;
      }
    })).containsExactlyInAnyOrder(true, false);
    assertThatThrownBy(() -> tickets.cancelarOrden(7)).isInstanceOf(ApiException.class);
  }

  private <T> List<T> enParalelo(Callable<T> operacion) throws Exception {
    var inicio = new CyclicBarrier(2);
    try (var executor = Executors.newVirtualThreadPerTaskExecutor()) {
      Callable<T> tarea = () -> { inicio.await(5, TimeUnit.SECONDS); return operacion.call(); };
      var primero = executor.submit(tarea);
      var segundo = executor.submit(tarea);
      return List.of(primero.get(10, TimeUnit.SECONDS), segundo.get(10, TimeUnit.SECONDS));
    }
  }
}
