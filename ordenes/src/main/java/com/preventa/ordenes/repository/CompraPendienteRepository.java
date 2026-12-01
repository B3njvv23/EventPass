package com.preventa.ordenes.repository;

import com.preventa.ordenes.model.CompraPendiente;
import java.time.Instant;
import java.util.List;
import org.springframework.data.jpa.repository.*;
import org.springframework.data.repository.query.Param;
import org.springframework.transaction.annotation.Transactional;

public interface CompraPendienteRepository extends JpaRepository<CompraPendiente, Long> {
  List<CompraPendiente> findTop20ByEnviadaFalseAndSiguienteIntentoBeforeOrderByOrdenIdAsc(
      Instant now);

  @Transactional
  @Modifying
  @Query("""
      update CompraPendiente j set j.despacho=:token, j.siguienteIntento=:vence
      where j.ordenId=:id and j.enviada=false and j.siguienteIntento <= :ahora
      """)
  int reclamar(@Param("id") long id, @Param("token") String token,
      @Param("ahora") Instant ahora, @Param("vence") Instant vence);

  @Transactional
  @Modifying
  @Query("""
      update CompraPendiente j set j.enviada=true, j.ultimoError=null, j.despacho=null
      where j.ordenId=:id and j.despacho=:token
      """)
  int confirmar(@Param("id") long id, @Param("token") String token);

  @Transactional
  @Modifying
  @Query("""
      update CompraPendiente j set j.intentos=j.intentos+1, j.siguienteIntento=:siguiente,
          j.ultimoError=:error, j.despacho=null where j.ordenId=:id and j.despacho=:token
      """)
  int reintentar(@Param("id") long id, @Param("token") String token,
      @Param("siguiente") Instant siguiente, @Param("error") String error);
}
