package com.preventa.ordenes;

import static org.assertj.core.api.Assertions.*;
import static org.mockito.ArgumentMatchers.*;
import static org.mockito.Mockito.*;

import com.preventa.ordenes.dto.OrdenDto.Respuesta;
import com.preventa.ordenes.model.*;
import com.preventa.ordenes.repository.CompraPendienteRepository;
import com.preventa.ordenes.service.*;
import java.util.List;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;
import org.springframework.beans.factory.ObjectProvider;
import software.amazon.awssdk.services.sqs.SqsClient;
import software.amazon.awssdk.services.sqs.model.SendMessageRequest;

class CompraDispatcherTest {
  @Test
  void conservaElTrabajoCuandoSqsFallaYReenviaElMismoIdAlRecuperarse() {
    var trabajos = mock(CompraPendienteRepository.class);
    var ordenes = mock(OrdenService.class);
    var sqs = mock(SqsClient.class);
    @SuppressWarnings("unchecked")
    ObjectProvider<SqsClient> proveedor = mock(ObjectProvider.class);
    when(proveedor.getObject()).thenReturn(sqs);
    var trabajo = new CompraPendiente();
    trabajo.setOrdenId(8L);
    when(trabajos.findTop20ByEnviadaFalseAndSiguienteIntentoBeforeOrderByOrdenIdAsc(any()))
        .thenReturn(List.of(trabajo));
    when(trabajos.reclamar(eq(8L), anyString(), any(), any())).thenReturn(1);
    when(ordenes.get(8)).thenReturn(new Respuesta(8L, 2L, 1L, 1, null, null,
        Orden.Estado.PENDIENTE, null, null));
    when(sqs.sendMessage(any(SendMessageRequest.class)))
        .thenThrow(new IllegalStateException("Servicio temporalmente indisponible"))
        .thenReturn(software.amazon.awssdk.services.sqs.model.SendMessageResponse.builder().messageId("ok").build());
    String url = "https://example.invalid/compras.fifo";
    var dispatcher = new CompraDispatcher(trabajos, ordenes, proveedor, "sqs", url);
    dispatcher.dispatch();
    verify(trabajos).reintentar(eq(8L), anyString(), any(), eq("IllegalStateException"));
    verify(trabajos, never()).confirmar(anyLong(), anyString());
    dispatcher.dispatch();
    var peticiones = ArgumentCaptor.forClass(SendMessageRequest.class);
    verify(sqs, times(2)).sendMessage(peticiones.capture());
    assertThat(peticiones.getAllValues()).allSatisfy(p -> {
      assertThat(p.queueUrl()).isEqualTo(url);
      assertThat(p.messageBody()).isEqualTo("8");
      assertThat(p.messageGroupId()).isEqualTo("8");
      assertThat(p.messageDeduplicationId()).isEqualTo("8");
    });
    verify(trabajos).confirmar(eq(8L), anyString());
  }
}
