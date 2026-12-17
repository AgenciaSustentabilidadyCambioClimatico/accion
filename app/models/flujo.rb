class Flujo < ApplicationRecord
  has_many :set_metas_acciones, dependent: :destroy
  has_many :tarea_pendientes, dependent: :destroy
  has_many :mapa_de_actores, dependent: :destroy
  belongs_to :contribuyente
  belongs_to :tipo_instrumento
  belongs_to :proyecto, optional: true, dependent: :destroy
  belongs_to :manifestacion_de_interes, optional: true, dependent: :destroy #dependencia creada para poder instanciar y usar el id de manifestación dentro de la vista _table en tarea_pendiente 
  belongs_to :registro_proveedor, optional: true, dependent: :destroy #dependencia creada para poder instanciar y usar el id de registro_proveedor dentro de la vista _table en tarea_pendiente
  belongs_to :ppp, foreign_key: :programa_proyecto_propuesta_id, class_name: :ProgramaProyectoPropuesta, optional: true, dependent: :destroy
  belongs_to :fondo_produccion_limpia, optional: true
  has_one :adhesion, dependent: :destroy
  #has_many :adhesion_elementos, through: :adhesion #DZC 2018-11-05 13:09:56 se agrega relación para efectos de la bandeja de entrada de la APL-032
  has_many :ppf_metas_establecimientos, dependent: :destroy

  has_many :auditorias, dependent: :destroy

  has_many :actividad_economica_flujos
  has_many :actividad_economicas, through: :actividad_economica_flujos

  has_many :comunas_flujos
  has_many :comunas, through: :comunas_flujos

  has_many :cuencas_flujo
  has_many :cuencas, through: :cuencas_flujo
  has_many :convocatorias
  has_many :contribuyente_temporal, class_name: 'Contribuyente'
  has_many :usuario_temporal, class_name: 'User'

  accepts_nested_attributes_for :manifestacion_de_interes
  accepts_nested_attributes_for :ppp
  accepts_nested_attributes_for :proyecto

  attr_accessor :user_id, :nombre_completo


  APL = 'Acuerdo de Producción Limpia'
  FPL = 'Fondo de Producción Limpia'
  PPF = 'Programas y Proyectos de Financiamiento'

  COD_FLJ_REG = 1000

  def adhesiones
    Adhesion.unscoped.where(flujo_id: self.id)
  end

  def adhesion_elementos
    AdhesionElemento.where(adhesion_id: self.adhesiones.pluck(:id))
  end


  def plazo_maximo_acciones_meses
    accion_plazo_mayor_anios = self.set_metas_acciones.where(plazo_unidad_tiempo: 0).order('plazo_valor DESC').first
    accion_plazo_mayor_meses = self.set_metas_acciones.where(plazo_unidad_tiempo: 1).order('plazo_valor DESC').first
    if accion_plazo_mayor_anios.nil? && accion_plazo_mayor_meses.nil?
      # si no hay accion pone plazo 0
      plazo = 0
    else
      plazo_anios = accion_plazo_mayor_anios.nil? ? 0 : accion_plazo_mayor_anios.plazo_valor*12
      plazo_meses = accion_plazo_mayor_meses.nil? ? 0 : accion_plazo_mayor_meses.plazo_valor
      plazo = plazo_anios > plazo_meses ? plazo_anios : plazo_meses
    end
    plazo
  end


  def nombre_instrumento
    nombre = "ACUERDO, PROYECTO O PROGRAMA NO INICIADO"
    if !self.proyecto.blank?   
      nombre = self.proyecto.nombre.blank? ? "Sin nombre": self.proyecto.nombre
    elsif !self.manifestacion_de_interes.blank?
      nombre = self.manifestacion_de_interes.nombre_acuerdo.blank? ? "Sin nombre": self.manifestacion_de_interes.nombre_acuerdo
    elsif !self.ppp.blank?
      nombre = self.ppp.nombre_propuesta.blank? ? "Sin nombre": self.ppp.nombre_propuesta
    elsif !self.fondo_produccion_limpia.blank?
      nombre = self.fondo_produccion_limpia.codigo_proyecto.blank? ? "Sin nombre": self.fondo_produccion_limpia.codigo_proyecto
    elsif !self.registro_proveedor.blank? || self.id == COD_FLJ_REG
      
      nombre = "Registro Proveedores"
    end
    nombre
  end

  def acuerdo
    nombre = nil
    if !self.fondo_produccion_limpia.blank?
      flujo = Flujo.find(self.fondo_produccion_limpia.flujo_apl_id)
      mdi = ManifestacionDeInteres.find(flujo.manifestacion_de_interes_id)
      nombre = mdi.nombre_acuerdo
    end
    nombre
  end

  def tipo_de_flujo
    if self.manifestacion_de_interes_id.present?
      return "APL"
    end
    if self.programa_proyecto_propuesta_id.present?
      return "PPF"
    end 
    #verificar que es ppl
    if self.proyecto_id.present?
      return "PPL"
    end
    if self.fondo_produccion_limpia_id.present?
      return "FPL"
    end
  end

  def subtipo_de_instrumento
    no_hay = 'Pendiente de aprobación'
    case self.tipo_de_flujo
      when 'APL'
        self.manifestacion_de_interes.tipo_instrumento.present? ? self.manifestacion_de_interes.tipo_instrumento.nombre_subtipo : no_hay
      when 'PPF'
        self.ppp.tipo_instrumento.present? ? self.ppp.tipo_instrumento.nombre_subtipo : no_hay
      when 'PPL'
        self.proyecto.tipo_instrumento.present? ? self.proyecto.tipo_instrumento.nombre_subtipo : no_hay
      when 'FPL'
        no_hay = tipo_instrumento.nombre
      else
        no_hay
    end
  end

  #DZC se obtienen label para reporte automatizado de avances - historial de instrumentos
  def nombre_para_raa 
    if self.tipo_de_flujo == "FPL"
      flujo_mdi = FondoProduccionLimpia.where(flujo_id: self.id).pluck(:flujo_apl_id)
      mdi_id = Flujo.find(flujo_mdi).pluck(:manifestacion_de_interes_id)
      nombre_acuerdo = ManifestacionDeInteres.find(mdi_id).pluck(:nombre_acuerdo).first
      return "ID #{self.id} - #{self.nombre_instrumento} - #{self.codigo_proyecto} - #{nombre_acuerdo}" 
    else  
      return "ID #{self.id} - #{self.tipo_de_flujo} - #{self.nombre_instrumento}"
    end
  end

  def apl?
    self.manifestacion_de_interes_id.present?
  end

  def ppf?
    self.programa_proyecto_propuesta_id.present?
  end

  def ppl?
    self.proyecto_id.present?
  end

  def fpl?
    self.fondo_produccion_limpia_id.present?
  end

  def codigo_proyecto
    case self.fondo_produccion_limpia.flujo.tipo_instrumento_id
    when TipoInstrumento::FPL_LINEA_1_1, TipoInstrumento::FPL_LINEA_5_1, TipoInstrumento::FPL_EXTRAPRESUPUESTARIO_DIAGNOSTICO
      "DyAPL"        
    when TipoInstrumento::FPL_LINEA_1_2_1, TipoInstrumento::FPL_LINEA_1_2_2, TipoInstrumento::FPL_EXTRAPRESUPUESTARIO_SEGUIMIENTO, TipoInstrumento::FPL_EXTRAPRESUPUESTARIO_SEGUIMIENTO_2
      "SyC"           
    else
      nil
    end
  end

  def set_metas_acciones_by_estandar estandar_id
    estandar = EstandarHomologacion.find(estandar_id)
    #self.set_metas_acciones.clear
    estandar.estandar_set_metas_acciones.each do |set|      
      nuevo_set = self.set_metas_acciones.create
      nuevo_set.accion_id = set.accion_id
      nuevo_set.materia_sustancia_id = set.materia_sustancia_id
      nuevo_set.meta_id = set.meta_id
      nuevo_set.criterio_inclusion_exclusion = set.criterio_inclusion_exclusion
      nuevo_set.descripcion_accion = set.descripcion_accion
      nuevo_set.detalle_medio_verificacion = set.detalle_medio_verificacion
      nuevo_set.alcance_id = set.alcance_id
      nuevo_set.id_referencia = set.id
      nuevo_set.modelo_referencia = 'EstandarSetMetasAccion'
      nuevo_set.save(validate: false)
    end
    #self.manifestacion_de_interes.documento_diagnosticos.clear
    #estandar.referencias.each do |documento|
    #  nuevo_documento = DocumentoDiagnostico.new
    #  nuevo_documento.archivo = File.open(documento.file.file) if documento.present?
    #  nuevo_documento.nombre = documento.file.basename if documento.present?
    #  nuevo_documento.manifestacion_de_interes_id = self.manifestacion_de_interes.id
    #  nuevo_documento.desde_estandar = true
    #  nuevo_documento.save
    #end
  end

  # DZC 2018-10-17 13:03:17 devuelve la matriz de datos para la vista 'gestionar mis instumentos', para el array de personas_id del mismo usuario
  def datos_para_gestionar(personas_id)
    personas_id = [personas_id] if !personas_id.is_a?(Array)
    datos = []
    roles = []
    accion_texto = "Aún no creadas"
    accion_url = nil
    auditoria_texto = "Sin resultados"
    auditoria_url = nil
    usuario = nil
    tarea_pendiente = nil 
    objeto_uno = nil
    objeto_dos = nil
    objeto_tres = nil
    objeto_cuatro = nil
    establecimientos_id = []
    actividades = nil
    manifestacion_de_interes_id = self.manifestacion_de_interes_id
    
    # DZC 2018-10-18 15:42:09 obtengo los roles de las personas, y el usuario correspondiente
    actores = MapaDeActor.where(flujo_id: self.id, persona_id: personas_id)
    actores.each do |actor|
      roles += [actor.rol.nombre]
      usuario = usuario.nil? ? actor.persona.user : usuario
    end
    if usuario.present?
      case self.tipo_de_flujo
        when "APL"
          tareas_pendientes = self.tarea_pendientes.where(user_id: usuario.id, tarea_id: Tarea::ID_APL_013, estado_tarea_pendiente_id: EstadoTareaPendiente::NO_INICIADA)
          tarea_pendiente = tareas_pendientes.blank? ? nil : tareas_pendientes.first
          if tarea_pendiente.present? #DZC 2018-10-18 15:44:19 (1) usuario tiene la APL-013 pendiente
            accion_texto = "Acciones acordadas"
            accion_url = "cargar_actualizar_entregable_diagnostico_manifestacion_de_interes_path"
            objeto_uno = tarea_pendiente
            objeto_dos = self
          else #DZC 2018-10-18 15:44:51 usuario NO tiene la APL-013 como pendiente
            if self.set_metas_acciones.present? #DZC 2018-10-18 15:45:50 (2) pero hay un set de metas y acciones para mostrar
              accion_texto = "Acciones acordadas"
              accion_url = "apl_set_metas_acciones_admin_gestionar_mis_instrumentos_path"
              objeto_uno = self
            end
          end
          # DZC 2018-11-06 22:35:55 el usuario tiene resultados de auditoría
          if self.auditorias.present?
            auditoria_texto = "Resultados de auditorías"
            auditoria_url = "admin_reporte_automatizado_avances_path"
            objeto_tres = self
          end
        when "PPF"
          tareas_pendientes = self.tarea_pendientes.where(user_id: usuario.id, tarea_id: Tarea::ID_PPF_018, estado_tarea_pendiente_id: EstadoTareaPendiente::NO_INICIADA)
          tarea_pendiente = tareas_pendientes.blank? ? nil : tareas_pendientes.first
          if tarea_pendiente.present? #DZC 2018-10-18 15:48:24 (1) usuario tiene la PPF-018 pendiente
            
            accion_texto = "Actividades"
            accion_url = "ppf_tarea_pendiente_set_metas_acciones_path"
            objeto_uno = tarea_pendiente
          else #DZC 2018-10-18 15:50:04 usuario NO tiene la PPF-018 como pendiente
            
            if self.ppf_metas_establecimientos.present? #DZC 2018-10-18 15:50:20 (2) pero tiene al menos un establecimiento con set de metas y acciones para mostrar

              establecimientos_id = []
              if (actores.where(rol_id: [Rol::REVISOR_TECNICO, Rol::COORDINADOR, Rol::CARGADOR_DATOS_ACUERDO, Rol::RESPONSABLE_ENTREGABLES]).size > 0) 
                #DZC 2018-10-18 19:54:52 si posee alguno de estos roles puede ver las metas y acciones de todos los establecimientos
                establecimientos_id = self.ppf_metas_establecimientos.pluck(:establecimiento_contribuyente_id).uniq
              elsif (actores.where(rol_id: Rol::RESPONSABLE_CUMPLIMIENTO_COMPROMISOS).size > 0) 
                #DZC 2018-10-18 19:56:51 en cambio, si posee este rol solo puede ver las metas y acciones de su propio establecimiento

                responsables_id = actores.where(rol_id: Rol::RESPONSABLE_CUMPLIMIENTO_COMPROMISOS).pluck(:persona_id).uniq
                responsables_establecimiento_contribuyente_id = Persona.where(id: responsables_id).pluck(:establecimiento_contribuyente_id)

                establecimientos_id = self.ppf_metas_establecimientos.pluck(:establecimiento_contribuyente_id).uniq & responsables_establecimiento_contribuyente_id
              end

               #DZC 2018-10-19 11:05:41 si se encontraron establecimientos se ejecuta el path respectivo
              if !establecimientos_id.blank?
                accion_texto = "Actividades"
                accion_url = "ppf_set_metas_acciones_admin_gestionar_mis_instrumentos_path"
                objeto_uno = self
              end
            end
          end
          if self.auditorias.present?
            auditoria_texto = "Resultados de auditorías"
            auditoria_url = "admin_reporte_automatizado_avances_path"
            objeto_tres = self
          end

        when "PPL"
          tareas_pendientes = self.tarea_pendientes.where(user_id: usuario.id, tarea_id: Tarea::ID_FPL_007, estado_tarea_pendiente_id: EstadoTareaPendiente::NO_INICIADA)
          tarea_pendiente = tareas_pendientes.blank? ? nil : tareas_pendientes.first
          if tarea_pendiente.present?
            accion_texto = "Actividades"
            accion_url = "calendario_seguimiento_fpl_proyecto_path"
            objeto_uno = tarea_pendiente.id
            objeto_dos = self.proyecto
          else
            #actividades = ProyectoActividad::get_actividades_calendario(proyecto.id)
            actividades = ProyectoActividad::get_actividades_calendario(proyecto_id)
            if actividades.present?
              accion_texto = "Actividades" 
              accion_url = "fpl_set_metas_acciones_admin_gestionar_mis_instrumentos_path"
              objeto_uno = self
            end
          end

          # DZC 2018-11-06 17:17:29 consideramos las tareas pendientes de rendiciones
          tareas_pendientes = self.tarea_pendientes.where(user_id: usuario.id, tarea_id: Tarea::ID_FPL_011, estado_tarea_pendiente_id: EstadoTareaPendiente::NO_INICIADA)
          tarea_pendiente = tareas_pendientes.blank? ? nil : tareas_pendientes.first
          if tarea_pendiente.present? # DZC 2018-11-06 17:41:30 el usuario tiene una FPL-011 pendiente
            auditoria_texto = "Estado de rendiciones"
            auditoria_url = "seguimiento_fpl_proyecto_rendicion_actividades_path"
            objeto_tres = tarea_pendiente
            objeto_cuatro = self.proyecto
          else # DZC 2018-11-06 17:41:59 no tiene una FPL-011
            # DZC 2018-11-06 17:42:09 pero tiene al menos
            

          end
        when "FPL"

      end
      datos << {
          tipo_instrumento: self.tipo_instrumento.nombre_tipo, #self.tipo_instrumento.nombre,
          subtipo_instrumento: self.subtipo_de_instrumento, 
          id_instrumento: self.id,
          manifestacion_de_interes_id: manifestacion_de_interes_id,
          nombre_instrumento: self.nombre_instrumento,
          roles: roles.sort.to_sentence,
          acciones_actividades: {
            texto: accion_texto,
            url: accion_url,
            objeto_uno: objeto_uno,
            objeto_dos: objeto_dos
          },
          establecimientos_id: establecimientos_id,
          auditorias_rendiciones: {
            texto: auditoria_texto,
            url: auditoria_url,
            objeto_uno: objeto_tres,
            objeto_dos: objeto_cuatro
          }
        }
    end
    datos
  end

  # DZC 2018-10-17 12:46:44 devuelve el listado de roles por usuario
  def roles_por_personas(personas_id) 
    personas_id = [personas_id] if !personas_id.is_a?(Array)
    actores = self.mapa_de_actores.where(persona_id: personas_id)
    roles = Rol.where(id: actores.pluck(:rol_id)).map{ |r| r.nombre}.sort
  end


  #DZC devuelve el listado de ids de tareas existentes en el flujo
  def tareas_del_flujo
    tareas_id = self.tarea_pendientes.pluck(:tarea_id).uniq
    Tarea.where(id: tareas_id).order(nombre: :asc)
  end

  #DZC devuelve la matriz de instancias históricas por flujo
  def instancias_del_flujo current_user
    instancias = []
    ascc = Contribuyente.find_by_rut(75980060)
    #Si es admin veo todo
    puedo_ver_tareas = current_user.is_admin? || current_user.is_ascc?
    personas = current_user.personas
    personas_id = personas.pluck(:id)
    if !puedo_ver_tareas
      #jefe de linea ve todo lo relacionado a los tipos de instrumento donde es responsable
      #consulto directo a responsables
      jefes_de_linea = Responsable::__personas_responsables(Rol::JEFE_DE_LINEA, self.tipo_instrumento_id)
      puedo_ver_tareas = (personas_id & jefes_de_linea.map{|jl| jl.id}).size > 0

      if !puedo_ver_tareas
        #los roles descritos abajo ven todo lo relacionado al flujo
        #por eso consulto al mapa de actores, para saber cual fue su rol de participacion en el flujo
        roles = self.mapa_de_actores.where(persona_id: personas.pluck(:id)).pluck(:rol_id)
        puedo_ver_tareas = (roles & [Rol::COORDINADOR, Rol::RESPONSABLE_ENTREGABLES, Rol::REVISOR_TECNICO]).size > 0
      end
    end

    jefes_de_linea_coordinadores = Responsable::__personas_responsables([Rol::JEFE_DE_LINEA, Rol::COORDINADOR], self.tipo_instrumento_id)
    puedo_ver_descargable_apl_018 = (personas_id & jefes_de_linea_coordinadores.map{|jlc| jlc.id}).size > 0
    apl_002_added = false
    apl_017_added = false 
    apl_025_added = false 
    apl_032_added = false 
    apl_032_1_added = false 

    self.tarea_pendientes.order(created_at: :asc).each do |tarea_pend| 
      documentos_asociados = [{nombre: "Sin documentos asociados", url: "", parametros: [], metodo: false}]
      t = tarea_pend
      estado = tarea_pend.estado_tarea_pendiente.nombre_historial
      pendiente = (tarea_pend.estado_tarea_pendiente_id == EstadoTareaPendiente::ENVIADA) ? tarea_pend : tarea_pend
      activacion = tarea_pend.created_at.strftime("%F %T")
      ejecucion = tarea_pend.created_at != tarea_pend.updated_at ? tarea_pend.updated_at.strftime("%F %T") : ""
      #finalmente solo puede ver la tarea en especifico si es el que la respondio
      puedo_ver_tarea = puedo_ver_tareas
      puedo_ver_tarea = tarea_pend.user_id == current_user.id if !puedo_ver_tarea

      if t.tarea.codigo == Tarea::COD_APL_002
        # Si el código es APL-002 y ya se añadió, saltar al siguiente
        next if apl_002_added
        # Marcar que el APL-002 ya fue añadido
        apl_002_added = true
      end

      if t.tarea.codigo == Tarea::COD_APL_017
        # Si el código es APL-017 y ya se añadió, saltar al siguiente
        next if apl_017_added
        # Marcar que el APL-017 ya fue añadido
        apl_017_added = true
      end

      if t.tarea.codigo == Tarea::COD_APL_025
        # Si el código es APL-025 y ya se añadió, saltar al siguiente
        next if apl_025_added
        # Marcar que el APL-025 ya fue añadido
        apl_025_added = true
      end

      if t.tarea.codigo == Tarea::COD_APL_032
        # Si el código es APL-032 y ya se añadió, saltar al siguiente
        next if apl_032_added
        # Marcar que el APL-032 ya fue añadido
        apl_032_added = true
      end

      if t.tarea.codigo == Tarea::COD_APL_032_1
        # Si el código es APL-032.1 y ya se añadió, saltar al siguiente
        next if apl_032_1_added
        # Marcar que el APL-032.1 ya fue añadido
        apl_032_1_added = true
      end


      if t.tarea.es_convocatoria?
        instancia = Convocatoria.where(flujo_id: self.id, tarea_codigo: t.tarea.codigo).pluck(:nombre)
      elsif t.tarea.es_minuta?
        tps = self.tarea_pendientes.where(tarea_id: t.tarea.id)
        convocatorias_ids = []
        tps.each do |tp|
          convocatorias_ids << tp.data[:convocatoria_id] if (tp.data.present? && tp.data.has_key?(:convocatoria_id))
        end
        convocatorias_ids = convocatorias_ids.uniq
        instancia = Convocatoria.where(flujo_id: self.id, id: convocatorias_ids).order(nombre: :asc).pluck(:nombre)
      elsif t.tarea.es_auditoria?
        # 
        instancia = []
        contador = 0
        self.auditorias.each do |aud|
          # 
          instancia << (aud.nombre.blank? ? "Sin nombre-#{contador+1}" : aud.nombre)
        end
      else
        instancia = ["Única"]
      end
      # Documentos asociados funcionará como arreglo de diferentes documentos con sus datos
      if t.tarea.codigo == Tarea::COD_APL_001
        if self.manifestacion_de_interes&.pdf_inicial_existe?
          documentos_asociados = [{nombre: "Manifestación de Interés Postulada", url: 'descargar_manifestacion_de_interes_inicial_pdf_admin_historial_instrumentos_path', parametros: [self.manifestacion_de_interes_id], metodo: true}]
        end
      elsif t.tarea.codigo == Tarea::COD_APL_005
        documentos_asociados = [{nombre: "Manifestación de Interés", url: 'descargar_manifestacion_pdf_archivo_admin_historial_instrumentos_path', parametros: [self.manifestacion_de_interes_id], metodo: true}]
      elsif t.tarea.codigo == Tarea::COD_APL_011
        documentos_asociados = []
        convocatorias_apl_once = Convocatoria.where(flujo_id: self.id).where(tarea_codigo: "APL-011").all
        tarea_pendiente = TareaPendiente.where(flujo_id: self.id, tarea_id: 57).first

        if convocatorias_apl_once.nil?
          documentos_asociados << {nombre: "Sin documentos aun", url: "", parametros: [], metodo: false}
        else
          documentos_asociados << {nombre: "Talleres de Diagnóstico Inicial", url: "descargar_compilado_adjuntos_path", parametros: [tarea_pendiente.id, codigo: "011"], metodo: true}
        end
      elsif t.tarea.codigo == Tarea::COD_APL_014
        tarea_pendiente = TareaPendiente.where(flujo_id: self.id, tarea_id: 66).first
        if self.manifestacion_de_interes.documento_diagnosticos.nil? || self.manifestacion_de_interes.documento_diagnosticos.empty?
          documentos_asociados = [{nombre: "Sin documentos aún"}]
        else 
          documentos_asociados = [{nombre: "Documentación Diagnóstico", url: 'descargar_compilado_manif_manifestacion_de_interes_path',parametros: [id: self.manifestacion_de_interes_id, tarea_pendiente_id: tarea_pendiente.id], metodo: true}]
        end 
      elsif t.tarea.codigo == Tarea::COD_APL_016
        convocatorias_apl = Convocatoria.where(flujo_id: self.id).where(tarea_codigo: "APL-016").all
        tarea_pendiente = TareaPendiente.where(flujo_id: self.id, tarea_id: 69).first
        if convocatorias_apl.nil?
          documentos_asociados = [{nombre: "Sin documentos aun", url: "", parametros: [], metodo: false}]
        else
          documentos_asociados = [{nombre: "Reuniones de Comité de Negociación", url: "descargar_compilado_adjuntos_path", parametros: [tarea_pendiente.id, codigo: "016"], metodo: true}]
        end
      elsif t.tarea.codigo == Tarea::COD_APL_018# && estado == "Ejecutada"
        informe_acuerdo = self.manifestacion_de_interes.informe_acuerdo
        if !informe_acuerdo.nil? && (tarea_pend.user_id == current_user.id || puedo_ver_descargable_apl_018)
          documentos_asociados = [{nombre: "Documento Borrador de Acuerdo", url: 'obtener_archivo_acuerdo_anexos_zip_path', parametros: [self.id], metodo: true }]
        end
      elsif t.tarea.codigo == Tarea::COD_APL_019
        #solo si es admin puede descargar el documento
        if current_user.is_admin?
          #agregamos documento personalizado para tarea APL-019
          documentos_asociados = [{nombre: "Observaciones de Informe y de Metas y Acciones", url: 'descargar_observaciones_informe_metas_acciones_admin_historial_instrumentos_path', parametros: [self.manifestacion_de_interes_id], metodo: true}]
        end
      elsif t.tarea.codigo == Tarea::COD_APL_022
        tarea_pendiente = TareaPendiente.find_by(flujo_id: self.id, tarea_id: 62)
        convocatoria = Convocatoria.find_by(flujo_id: self.id, tarea_codigo: "APL-021")
        
        # Navegación segura para evitar errores 500 si la convocatoria no tiene minuta
        minuta = convocatoria&.minuta

        if minuta.present? && (minuta.acta.present? rescue false)
          acta = {
            nombre: "Texto Acuerdo Firmado", 
            url: "archivo_generico_path", 
            parametros: [{ modelo: 'minuta', id: minuta.id, campo: 'acta' }], 
            metodo: true
          }
        else
          acta = { nombre: "Sin documentos aun", url: "", parametros: [], metodo: false }
        end

        if minuta.present? && (minuta.archivo_resolucion.present? rescue false)
          resolucion = {
            nombre: "Resolución Aprueba APL", 
            url: "archivo_generico_path", 
            parametros: [{ modelo: 'minuta', id: minuta.id, campo: 'archivo_resolucion' }], 
            metodo: true
          }
        else
          resolucion = { nombre: "Sin documentos aun", url: "", parametros: [], metodo: false }
        end
        
        documentos_asociados = [acta, resolucion]
      elsif t.tarea.codigo == Tarea::COD_APL_028
        tarea_pendiente = TareaPendiente.where(flujo_id: self.id, tarea_id: 54).first
        documentos_asociados = [{nombre: "Documentos Adhesiones", url: "descargar_compilado_adhesion_path", parametros: [tarea_pendiente], metodo: true}]
      elsif t.tarea.codigo == Tarea::COD_APL_030
        documentos_asociados = []
        convocatorias_apl = Convocatoria.where(flujo_id: self.id).where(tarea_codigo: "APL-030").all
        tarea_pendiente = TareaPendiente.where(flujo_id: self.id, tarea_id: 69).first
        if convocatorias_apl.nil?
          documentos_asociados << {nombre: "Sin documentos aun", url: "", parametros: [], metodo: false}
        else
          documentos_asociados << {nombre: "Reuniones de Comité de Negociación", url: "descargar_compilado_adjuntos_path", parametros: [tarea_pendiente.id, codigo: "030"], metodo: true}
        end
      elsif t.tarea.codigo == Tarea::COD_APL_042
        if self.tarea_pendientes.where(tarea_id: [Tarea::ID_APL_041, Tarea::ID_APL_042]).where(estado_tarea_pendiente_id: EstadoTareaPendiente::NO_INICIADA).length == 0
          documentos_asociados = [{nombre: 'Informe de Impacto', url: self.manifestacion_de_interes.informe_impacto.documento.url}]
        end
      elsif t.tarea.codigo == Tarea::COD_APL_039
        #admin, usuario con cargo encargado encuestas de ascc y roles de tarea autorizados
        allow = current_user.is_admin?
        if !allow
          #evaluo si tiene cargo descrito
          personas.where(contribuyente_id: ascc.id).each do |p|

            allow = p.persona_cargos.where(cargo_id: Cargo::ENCARGADO_ENCUESTAS).count > 0
            break if allow
          end
        end
        if !allow
          #evaluo si tiene rol de flujo autorizado
          #roles_autorizados = t.encuesta_descarga_roles.pluck(:rol_id)
          #allow = MapaDeActor.where(persona_id: personas_id, rol_id: roles_autorizados).count > 0
          allow = 1
        end

        if allow
          documentos_asociados = [{nombre: 'Encuestas diagnóstico general', url: "modal"}]
          lista = {}
          self.tarea_pendientes.where(tarea_id: t.id).each do |tp|
            auditoria = tp.determina_auditoria
            lista[auditoria.id] = {nombre: auditoria.nombre, id: auditoria.id} if !lista.has_key?(auditoria.id)
          end
          documentos_asociados[:lista] = lista.values
        end
      elsif t.tarea.es_una_encuesta && t.tarea.codigo != Tarea::COD_APL_039
        #admin, usuario con cargo encargado encuestas de ascc y roles de tarea autorizados
        allow = current_user.is_admin?
        if !allow
          #evaluo si tiene cargo descrito
          personas.where(contribuyente_id: ascc.id).each do |p|
            allow = p.persona_cargos.where(cargo_id: Cargo::ENCARGADO_ENCUESTAS).count > 0
            break if allow
          end
        end
        if !allow
          #evaluo si tiene rol de flujo autorizado
          #roles_autorizados = t.encuesta_descarga_roles.pluck(:rol_id)
          #allow = MapaDeActor.where(persona_id: personas_id, rol_id: roles_autorizados).count > 0
          
          allow = 1
        end

        if allow
          nombre_boton = "Resultado encuesta"
          nombre_boton = "Encuesta diagnóstico general" if t.tarea.codigo == Tarea::COD_APL_015
          documentos_asociados = [{nombre: nombre_boton, url: 'descargar_respuesta_encuesta_admin_historial_instrumentos_path', parametros: [self.manifestacion_de_interes_id, t.tarea_id], metodo: true}]
        end
      
      end
      tareas_auditoria = {}
      if t.tarea.codigo == Tarea::COD_APL_033
        self.tarea_pendientes.where(tarea_id: t.id).each do |tp|
          auditoria = tp.determina_auditoria
          tareas_auditoria[auditoria.id] = {nombre: auditoria.nombre, id: auditoria.id, tarea_pendiente_id: tp.id} if !tareas_auditoria.has_key?(auditoria.id)
        end
        tareas_auditoria = tareas_auditoria.values
      end
      tareas_validaciones = {}
      if t.tarea.codigo == Tarea::COD_APL_034
        self.tarea_pendientes.where(tarea_id: t.id).order(data: :asc).each do |tp|
          auditoria = tp.determina_auditoria
          tareas_validaciones[tp.user_id] = {nombre: tp.user.nombre_completo, validaciones: []} if !tareas_validaciones.has_key?(tp.user_id)
          tareas_validaciones[tp.user_id][:validaciones] << {nombre: auditoria.nombre, tarea_pendiente_id: tp.id, finalizada: tp.no_esta_pendiente?}
        end
        tareas_validaciones = tareas_validaciones.values
        estado = "Ejecutada"
      end

      # Inicializa tareas_validaciones_fpl_05 como un arreglo vacío
      tareas_validaciones_fpl_05 = []
      revision_juridica = 1

      # Comprueba si la tarea tiene el código FPL_05
      if t.tarea.codigo == Tarea::COD_FPL_05
        # Intenta encontrar el cuestionario relevante
        tarea_fondo_fpl_09 = Tarea.find_by_codigo(Tarea::COD_FPL_09)
        existe_fpl_09 = TareaPendiente.where(tarea_id: tarea_fondo_fpl_09.id, flujo_id: self.id).count
 
        tarea_fondo = Tarea.find_by_codigo(Tarea::COD_FPL_09)
        maximo = TareaPendiente.where(tarea_id: tarea_fondo.id, flujo_id: self.id).count
        # Asegúrate de que se encontró el cuestionario y que tiene una revisión válida
        if existe_fpl_09 >= 1
          # Genera un rango de números hasta la revisión máxima
          1.upto(maximo) do |numero|
            # Añade cada número al arreglo
            tareas_validaciones_fpl_05 << numero 
            documentos_asociados = [{nombre: "", url: "", parametros: [], metodo: false}]
          end
        end
      end 

      # Inicializa tareas_validaciones_fpl_06 como un arreglo vacío
      tareas_validaciones_fpl_06 = []

      # Comprueba si la tarea tiene el código FPL_06
      if t.tarea.codigo == Tarea::COD_FPL_06
        # Intenta encontrar el cuestionario relevante
        cuestionario_fpl = CuestionarioFpl.where(flujo_id: self.id, tipo_cuestionario_id: 4).first 

        # Asegúrate de que se encontró el cuestionario y que tiene una revisión válida
        if cuestionario_fpl && cuestionario_fpl.revision
          # Genera un rango de números hasta la revisión máxima
          maximo = cuestionario_fpl.revision
          1.upto(maximo) do |numero|
            # Añade cada número al arreglo
            tareas_validaciones_fpl_06 << numero 
            documentos_asociados = [{nombre: "", url: "", parametros: [], metodo: false}]
          end
        end
      end 

      tareas_validaciones_fpl_11 = false
      documentos_fpl = nil
      if t.tarea.codigo == Tarea::COD_FPL_11
        @fondo_produccion_limpia = FondoProduccionLimpia.where(flujo_id: self.id).first
        documentos_fpl = @fondo_produccion_limpia
        if @fondo_produccion_limpia.archivo_resolucion.present?
          # Obtener la ruta completa del archivo
          archivo_resolucion_ruta = @fondo_produccion_limpia.archivo_resolucion.file.path

          # Extraer el nombre del archivo
          archivo_resolucion = File.basename(archivo_resolucion_ruta)
          
          if archivo_resolucion != nil
            documentos_asociados = [{nombre: "", url: "", parametros: [], metodo: false}]
          end
          tareas_validaciones_fpl_11 = true
        end
      end

      if t.tarea.codigo == Tarea::COD_APL_025 || t.tarea.codigo == Tarea::COD_APL_032
        responsable_tarea = tarea_pend.tarea.responsables_de_la_tarea(self.id)
      else
        responsable_tarea = [tarea_pend.user&.nombre_completo].compact.reject(&:blank?)
      end

      instancias << {
        tipo_instrumento: self.tipo_instrumento.nombre,
        id_instrumento: self.id,
        nombre_instrumento: self.nombre_instrumento,
        tarea: t.tarea,
        manifestacion_de_interes: self.manifestacion_de_interes,
        nombre_tarea: t.tarea.nombre,
        responsables: responsable_tarea,
        documentos_asociados: documentos_asociados,
        instancia: instancia,
        estado: estado,
        pendiente: pendiente,
        puedo_ver_tarea: puedo_ver_tarea,
        auditorias_tarea_033: tareas_auditoria,
        validaciones_tarea_034: tareas_validaciones,
        tarea_fpl_05: tareas_validaciones_fpl_05,
        tarea_fpl_06: tareas_validaciones_fpl_06,
        tarea_fpl_11: tareas_validaciones_fpl_11,
        documentos_fpl: documentos_fpl,
        activacion: activacion,
        ejecucion: ejecucion
      } 
    end
    instancias
  end

  def instancias_del_flujo_fpl current_user
    instancias = []
    ascc = Contribuyente.find_by_rut(75980060)
    puedo_ver_tareas = current_user.is_admin? || current_user.is_ascc?
    personas = current_user.personas
    personas_id = personas.pluck(:id)

    if !puedo_ver_tareas
      jefes_de_linea = Responsable::__personas_responsables(Rol::JEFE_DE_LINEA, self.tipo_instrumento_id)
      puedo_ver_tareas = (personas_id & jefes_de_linea.map{|jl| jl.id}).size > 0

      if !puedo_ver_tareas
        roles = self.mapa_de_actores.where(persona_id: personas.pluck(:id)).pluck(:rol_id)
        puedo_ver_tareas = (roles & [Rol::COORDINADOR, Rol::RESPONSABLE_ENTREGABLES, Rol::REVISOR_TECNICO]).size > 0
      end
    end

    jefes_de_linea_coordinadores = Responsable::__personas_responsables([Rol::JEFE_DE_LINEA, Rol::COORDINADOR], self.tipo_instrumento_id)
    puedo_ver_descargable_apl_018 = (personas_id & jefes_de_linea_coordinadores.map{|jlc| jlc.id}).size > 0

    # DEDUPLICACIÓN DINÁMICA MEDIANTE CLAVES ÚNICAS (TAREA + RENDICIÓN)
    tareas_procesadas_keys = Set.new
    revision = 1
    revision_juridica = 1

    self.tarea_pendientes.order(id: :asc).each do |tarea_pend|
      documentos_asociados = [{nombre: "Sin documentos asociados", url: "", parametros: [], metodo: false}]
      estado = tarea_pend.estado_tarea_pendiente.nombre_historial
      pendiente = (tarea_pend.estado_tarea_pendiente_id == EstadoTareaPendiente::ENVIADA) ? tarea_pend : tarea_pend
      activacion = tarea_pend.created_at.strftime("%F %T")
      ejecucion = tarea_pend.created_at != tarea_pend.updated_at ? tarea_pend.updated_at.strftime("%F %T") : ""
      
      puedo_ver_tarea = puedo_ver_tareas
      puedo_ver_tarea = tarea_pend.user_id == current_user.id if !puedo_ver_tarea

      codigo = tarea_pend.tarea.codigo.to_s

      # DEDUPLICAR SI LA TAREA ES GENERADA PARA MÚLTIPLES ACTORES EN PARALELO
      if ['FPL-02', 'FPL-13', 'FPL-16'].include?(codigo)
        d_hash = if tarea_pend.respond_to?(:data_parsed)
                   tarea_pend.data_parsed
                 elsif tarea_pend.data.is_a?(Hash)
                   tarea_pend.data
                 elsif tarea_pend.data.is_a?(String) && tarea_pend.data.present?
                   (YAML.safe_load(tarea_pend.data, permitted_classes: [Symbol, Date, Time, ActiveSupport::HashWithIndifferentAccess]) rescue {})
                 else
                   {}
                 end
        d_hash = d_hash.with_indifferent_access if d_hash.respond_to?(:with_indifferent_access)

        rend_id = d_hash[:rendicion_fpl_id].presence || (tarea_pend.determina_rendicion.id rescue nil)
        mes_rend = d_hash[:mes_a_rendir].presence || (tarea_pend.determina_rendicion.mes_a_rendir rescue nil)

        clave_unica = if rend_id.present?
                        "#{codigo}_rend_#{rend_id}"
                      elsif mes_rend.present?
                        "#{codigo}_mes_#{mes_rend}"
                      else
                        "#{codigo}_lote_#{tarea_pend.created_at.to_i / 30}"
                      end

        next if tareas_procesadas_keys.include?(clave_unica)
        tareas_procesadas_keys.add(clave_unica)
      end

      if tarea_pend.tarea.es_convocatoria?
        instancia = Convocatoria.where(flujo_id: self.id, tarea_codigo: tarea_pend.tarea.codigo).pluck(:nombre)
      elsif tarea_pend.tarea.es_minuta?
        tps = self.tarea_pendientes.where(tarea_id: tarea_pend.tarea.id)
        convocatorias_ids = []
        tps.each do |tp|
          convocatorias_ids << tp.data[:convocatoria_id] if (tp.data.present? && tp.data.has_key?(:convocatoria_id))
        end
        convocatorias_ids = convocatorias_ids.uniq
        instancia = Convocatoria.where(flujo_id: self.id, id: convocatorias_ids).order(nombre: :asc).pluck(:nombre)
      elsif tarea_pend.tarea.es_auditoria?
        instancia = []
        contador = 0
        self.auditorias.each do |aud|
          instancia << (aud.nombre.blank? ? "Sin nombre-#{contador+1}" : aud.nombre)
        end
      else
        instancia = ["Única"]
      end

      tareas_validaciones_fpl_05 = []
      if tarea_pend.tarea.codigo == Tarea::COD_FPL_05
        tarea_fondo_fpl_09 = Tarea.find_by_codigo(Tarea::COD_FPL_09)
        existe_fpl_09 = TareaPendiente.where(tarea_id: tarea_fondo_fpl_09.id, flujo_id: self.id).count

        tarea_fondo = Tarea.find_by_codigo(Tarea::COD_FPL_05)
        maximo = TareaPendiente.where(tarea_id: tarea_fondo.id, flujo_id: self.id).count
        if existe_fpl_09 >= 1
          if revision_juridica <= maximo && revision_juridica <= existe_fpl_09
            tareas_validaciones_fpl_05 << revision_juridica
            documentos_asociados = [{nombre: "", url: "", parametros: [], metodo: false}]
            revision_juridica += 1
          end
        end
      end 

      tareas_validaciones_fpl_06 = []
      if tarea_pend.tarea.codigo == Tarea::COD_FPL_06
        cuestionario_fpl = CuestionarioFpl.where(flujo_id: self.id, tipo_cuestionario_id: 4).first 
        if cuestionario_fpl && cuestionario_fpl.revision
          maximo = cuestionario_fpl.revision
          if revision <= maximo
            tareas_validaciones_fpl_06 << revision
            documentos_asociados = [{nombre: "", url: "", parametros: [], metodo: false}]
            revision += 1
          end
        end
      end 

      tareas_validaciones_fpl_11 = false
      documentos_fpl = nil
      if tarea_pend.tarea.codigo == Tarea::COD_FPL_11
        @fondo_produccion_limpia = FondoProduccionLimpia.where(flujo_id: self.id).first
        documentos_fpl = @fondo_produccion_limpia
        if @fondo_produccion_limpia.archivo_resolucion.present?
          archivo_resolucion_ruta = @fondo_produccion_limpia.archivo_resolucion.file.path
          archivo_resolucion = File.basename(archivo_resolucion_ruta)
          
          if archivo_resolucion != nil
            documentos_asociados = [{nombre: "", url: "", parametros: [], metodo: false}]
          end
          tareas_validaciones_fpl_11 = true
        end
      end

      if tarea_pend.tarea.codigo == Tarea::COD_FPL_16
        responsable_tarea = tarea_pend.tarea.responsables_de_la_tarea(self.id)
      else
        responsable_tarea = [tarea_pend.user&.nombre_completo].compact.reject(&:blank?)
      end

      instancias << {
        tipo_instrumento: self.tipo_instrumento.nombre,
        id_instrumento: self.id,
        nombre_instrumento: self.nombre_instrumento,
        tarea: tarea_pend.tarea,
        manifestacion_de_interes: self.manifestacion_de_interes,
        nombre_tarea: tarea_pend.tarea.nombre,
        responsables: responsable_tarea,
        documentos_asociados: documentos_asociados,
        instancia: instancia,
        estado: estado,
        pendiente: pendiente,
        puedo_ver_tarea: puedo_ver_tarea,
        auditorias_tarea_033: {},
        validaciones_tarea_034: {},
        tarea_fpl_05: tareas_validaciones_fpl_05,
        tarea_fpl_06: tareas_validaciones_fpl_06,
        tarea_fpl_11: tareas_validaciones_fpl_11,
        documentos_fpl: documentos_fpl,
        activacion: activacion,
        ejecucion: ejecucion
      } 
    end
    instancias 
  end

  # DZC 2018-10-30 15:31:04 devuelve el listado de usuarios con tareas pendientes en el flujo
  def usuarios_con_tarea_pendiente
    usuarios_con_tareas_pendientes = self.tarea_pendientes.where(estado_tarea_pendiente_id: EstadoTareaPendiente::NO_INICIADA).pluck(:user_id).uniq
    User.where(id: usuarios_con_tareas_pendientes)
  end

  # DZC 2018-10-30 17:26:43 devuelve el listado de actores con tareas pendientes en el flujo
  def actores_con_tareas_pendientes
    personas_id = Persona.where(user_id: self.usuarios_con_tarea_pendiente.pluck(:id)).pluck(:id)
    self.mapa_de_actores.where(persona_id: personas_id)
  end

  # DZC 2018-10-30 17:27:00 devuelve los ruts de los actores con tareas pendientes en el flujo
  def ruts_actores_con_tareas_pendientes
    actores_con_tareas_pendientes = self.actores_con_tareas_pendientes.pluck(:persona_id).uniq
    personas_con_tarea_pendiente = Persona.where(id: actores_con_tareas_pendientes).pluck(:user_id).uniq
    User.where(id: personas_con_tarea_pendiente).pluck(:rut).uniq
  end


  def tipo_instrumento_por_proceso
    if !self.proyecto.blank? 
      instrumento = self.proyecto.nombre.blank? ? "Sin nombre": self.proyecto.nombre
    elsif !self.manifestacion_de_interes.blank?
      instrumento = self.manifestacion_de_interes.nombre_acuerdo.blank? ? "Sin nombre": self.manifestacion_de_interes.nombre_acuerdo
    elsif !self.ppp.blank?
      instrumento = self.ppp.nombre_propuesta.blank? ? "Sin nombre": self.ppp.nombre_propuesta
    elsif !self.fondo_produccion_limpia.blank?
      instrumento = self.fondo_produccion_limpia.codigo_proyecto.blank? ? "Sin nombre": self.fondo_produccion_limpia.codigo_proyecto
    end
    instrumento
  end


  # DZC 2018-11-06 14:04:30 duplica todas las tareas pendientes por rol de origen para el rol/usuario en el flujo actual
  def duplica_pendientes_para_responsable_especifico(usuario_destino_id, rol_id=Rol::RESPONSABLE_ENTREGABLES)
    (usuario_destino_id = usuario_destino_id.is_a?(Array)? usuario_destino_id : [usuario_destino_id])

    actores_por_mapa_de_actor = self.mapa_de_actores.where(rol_id: rol_id).uniq
    personas_por_mapa_de_actor_id = actores_por_mapa_de_actor.pluck(:persona_id).uniq
    personas_por_mapa_de_actor = Persona.where(id: personas_por_mapa_de_actor_id).uniq

    
    contribuyentes_id = personas_por_mapa_de_actor.pluck(:contribuyente_id).uniq

    personas_por_tabla_responsables_id = Responsable.responsables_por_rol(rol_id, contribuyentes_id, self.tipo_instrumento_id).pluck(:id).uniq

    personas_id = personas_por_mapa_de_actor_id + personas_por_tabla_responsables_id

    usuarios_id = User.includes([:personas]).where("personas.id" => personas_id).pluck(:id)

    tareas_id = Tarea.where(rol_id: rol_id).pluck(:id)
    
    self.tarea_pendientes.where(tarea_id: tareas_id, estado_tarea_pendiente_id: EstadoTareaPendiente::NO_INICIADA, user_id: usuarios_id).each do |tp|
      usuario_destino_id.each do |ud|
        
        TareaPendiente.find_or_create_by(
          flujo_id: self.id,
          tarea_id: tp.tarea_id,
          estado_tarea_pendiente: tp.estado_tarea_pendiente,
          user_id: ud,
          data: tp.data,
          resultado: tp.resultado,
          primera_ejecucion: tp.primera_ejecucion 
        )     
      end     
    end
  end

end
