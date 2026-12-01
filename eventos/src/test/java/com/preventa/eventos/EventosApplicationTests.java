package com.preventa.eventos;

import static org.assertj.core.api.Assertions.*;
import com.preventa.eventos.dto.EventoDto.*;
import com.preventa.eventos.exception.ApiException;
import com.preventa.eventos.service.EventoService;
import java.math.BigDecimal;
import java.time.OffsetDateTime;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.test.context.ActiveProfiles;

@SpringBootTest
@ActiveProfiles("test")
class EventosApplicationTests {
  @Autowired EventoService eventos;

  @Test
  void unaRedeliveryConservaAforoYUnaLiberacionLoRestituyeSoloUnaVez() {
    long evento = eventos.guardar(null, new Solicitud("Feria", "Santiago",
        OffsetDateTime.now().plusDays(1), 2, BigDecimal.TEN)).id();
    var reserva = new SolicitudReserva(18L, 2);
    assertThat(eventos.reservar(evento, reserva).disponibles()).isZero();
    assertThat(eventos.reservar(evento, reserva).disponibles()).isZero();
    assertThatThrownBy(() -> eventos.reservar(evento, new SolicitudReserva(19L, 1)))
        .isInstanceOf(ApiException.class);
    eventos.liberar(evento, 18);
    eventos.liberar(evento, 18);
    assertThat(eventos.get(evento).getReservados()).isZero();
  }
}
