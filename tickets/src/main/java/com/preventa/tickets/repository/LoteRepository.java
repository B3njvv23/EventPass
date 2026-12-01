package com.preventa.tickets.repository;

import com.preventa.tickets.model.Lote;
import jakarta.persistence.LockModeType;
import java.util.*;
import org.springframework.data.jpa.repository.*;
import org.springframework.data.repository.query.Param;

public interface LoteRepository extends JpaRepository<Lote, Long> {
  // El índice primario arbitra el primer INSERT incluso cuando todavía no existe una fila que bloquear.
  @Modifying
  @Query(value = """
      insert into lote (orden_id, usuario_id, evento_id, cantidad) values (:orden, :usuario, :evento, :cantidad)
      on duplicate key update orden_id = orden_id
      """, nativeQuery = true)
  void asegurarLote(@Param("orden") long orden, @Param("usuario") long usuario,
      @Param("evento") long evento, @Param("cantidad") int cantidad);

  @Lock(LockModeType.PESSIMISTIC_WRITE)
  @Query("select l from Lote l where l.ordenId=:id")
  Optional<Lote> locked(@Param("id") Long id);
}
