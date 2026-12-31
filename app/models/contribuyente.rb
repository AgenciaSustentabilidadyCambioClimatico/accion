class Contribuyente < ApplicationRecord
	attr_accessor :filter_mode, :es_para_seleccion, :buscar_por_actividad_economica, :actividad_economica_id, :resultado_mostrados, :nombre_de_establecimiento, :tipo_de_establecimiento, :from_establecimientos, :custom_id, :data_table, :nombre_maquinaria, :numero_serie, :patente, :es_maquinaria, :seleccion_basica, :tipo_instrumento

	has_many :dato_anual_contribuyentes, foreign_key: :contribuyente_id, dependent: :destroy
	has_many :establecimiento_contribuyentes, foreign_key: :contribuyente_id, inverse_of: :contribuyente, dependent: :destroy
	has_many :actividad_economica_contribuyentes, foreign_key: :contribuyente_id, dependent: :destroy
	has_many :actividad_economicas, through: :actividad_economica_contribuyentes
	has_many :personas, dependent: :destroy
	has_many :maquinarias, dependent: :destroy
	has_many :otros, dependent: :destroy
	has_many :equipo_empresas
	belongs_to :contribuyente, optional: true
	belongs_to :flujo, optional: true

	serialize :fields_visibility, coder: YAML

	accepts_nested_attributes_for :actividad_economica_contribuyentes, :allow_destroy => true, reject_if: :all_blank
	accepts_nested_attributes_for :establecimiento_contribuyentes, :allow_destroy => true, reject_if: :all_blank
	accepts_nested_attributes_for :dato_anual_contribuyentes, :allow_destroy => true, reject_if: :all_blank

	validates :rut, presence: true, if: proc{!self.filter_mode}
	validates :dv, presence: true, if: proc{!self.filter_mode}
	validates :razon_social, presence: true, if: proc{!self.filter_mode}
	#validates_uniqueness_of :rut, if: proc{!self.filter_mode && self.contribuyente_id.nil?}

	validate :filter_data, if: proc{self.filter_mode==true && self.from_establecimientos==false}
	validate :rut_dv, if: proc{!self.filter_mode}

	#Se añade ya que se deben excluir las insituciones temporales
	# validate :rut_unico, if: proc{!self.filter_mode && self.contribuyente_id.nil?}

	alias_attribute :nombre, :razon_social

	default_scope { where(temporal: false) }

	#validates :tipo_institucion ,presence: true
	attr_accessor :tipo_institucion, :tipo_institucion_id, :direccion, :region, :comuna, :codigo_ciiuv4,:es_fpl

	def rut_unico
		busqueda_identico = Contribuyente.where(rut: self.rut, temporal: false).first
		if !busqueda_identico.blank? && busqueda_identico.id != self.id
			errors.add(:rut, "Este RUT ya está siendo utilizado")
		end
	end

	def filter_data
		if (self.rut.blank? && self.razon_social.blank? && self.actividad_economica_id.blank? )
			errors.add(:rut, "Indique un RUT")
			#errors.add(:dv, "Indique el dígito verificador del RUT")
			errors.add(:razon_social, "Indique la razón social")
			errors.add(:actividad_economica_id, "Indique una actividad económica")
		#elsif (self.dv.blank? && ! self.rut.blank?)
		#	errors.add(:dv, "Indique el dígito verificador del RUT")
		#elsif (self.rut.blank?)
		#	errors.add(:rut, "Indique el RUT del dígito verificador")
		elsif (! self.razon_social.blank? && self.razon_social.size < 4)
			errors.add(:razon_social, "Indique escribir un nombre igual o mayor a 4 caracteres")
		end
	end

	def rut_dv
		if ( ! self.rut.blank? && ! self.dv.blank? )
			unless "#{self.rut}-#{self.dv}".rut_valid?
				errors.add(:rut, "Indique un RUT válido")
				errors.add(:dv, "El dígito verificador no corresponde al RUT ingresado")
			end
		end
	end

	def rut_completo
		"#{self.rut.blank? ? 'sin-rut' : self.rut}-#{self.dv.blank? ? 'sin-dígito-verificador' : self.dv}"
	end

	def direccion_principal
		if establecimiento_contribuyentes.loaded?
			establecimiento_contribuyentes.find(&:casa_matriz) || establecimiento_contribuyentes.first
		else
			establecimiento_contribuyentes.find_by(casa_matriz: true) || establecimiento_contribuyentes.first
		end
	end

	def direccion_casa_matriz(as_string=true, full=false)
		direccion_hash = { direccion: "Dirección no encontrada", comuna: nil, region: nil, pais: nil }
		ec = direccion_principal
		unless ec.blank?
			direccion_hash[:direccion] = "#{ec.direccion}"
			if full
				comuna = ec.comuna
				provincia = comuna&.provincia
				region = provincia&.region
				pais = region&.pais

				direccion_hash[:id] = ec.id
				direccion_hash[:comuna] = comuna&.nombre
				direccion_hash[:region] = region&.nombre
				direccion_hash[:pais] = pais&.nombre
			end
		end
		if as_string
			direccion_hash.inject("") { |s, (k, v)| s += "#{v} " unless v.blank?; s }.strip
		else
			direccion_hash
		end
	end

	def tipo_contribuyente
		tipo_string = "Tipo contribuyente no informado"

		if dato_anual_contribuyentes.loaded?
			tc = dato_anual_contribuyentes
				.select { |d| d.tipo_contribuyente_id.present? }
				.max_by { |d| d.periodo || -Float::INFINITY }
			tipo_string = tc.tipo_contribuyente.nombre if tc&.tipo_contribuyente
		else
			tc = dato_anual_contribuyentes
				.includes(:tipo_contribuyente)
				.where.not(tipo_contribuyente_id: nil)
				.order(periodo: :desc)
				.first
			tipo_string = tc.tipo_contribuyente.nombre if tc&.tipo_contribuyente
		end

		tipo_string
	end

	def tipo_contribuyente_id
		if dato_anual_contribuyentes.loaded?
			tc = dato_anual_contribuyentes
				.select { |d| d.tipo_contribuyente_id.present? }
				.max_by { |d| d.periodo || -Float::INFINITY }
			tc&.tipo_contribuyente_id
		else
			dato_anual_contribuyentes
				.where.not(tipo_contribuyente_id: nil)
				.order(periodo: :desc)
				.pick(:tipo_contribuyente_id)
		end
	end

	#DZC
	def determina_establecimientos
		establecimientos = EstablecimientoContribuyente.where(contribuyente_id: self.id).all
	end

	# DZC 2018-11-13 11:27:19 se modifica para correcta aplicación de filtros de auditoría y elemento adherido
	def obtiene_procentaje_cumplimiento(flujo_id, auditoria_especifica=nil, elemento_especifico=nil)
		adhesiones = Adhesion.unscoped.where(flujo_id: flujo_id)
		personas = self.personas
		if auditoria_especifica.present?
			auditorias = auditoria_especifica.is_a?(Auditoria) ? [auditoria_especifica]: auditoria_especifica
		else
			auditorias = Auditoria.where(flujo_id: flujo_id)
		end
		if elemento_especifico.present?
			adhesion_elementos = elemento_especifico.is_a?(AdhesionElemento) ? [elemento_especifico] : elemento_especifico
		else
			adhesion_elementos = AdhesionElemento.where(adhesion_id: adhesiones.pluck(:id), persona_id: personas.pluck(:id))
		end

		auditoria_elementos = AuditoriaElemento.where(auditoria_id: auditorias.pluck(:id), adhesion_elemento_id: adhesion_elementos.pluck(:id))
		total_auditorias_cumple_aplica = auditoria_elementos.where(cumple: true, aplica: true).size.to_f
		total_auditorias_aplica = auditoria_elementos.where(aplica: true).size.to_f
		porcentaje = (total_auditorias_aplica > 0)? (total_auditorias_cumple_aplica/total_auditorias_aplica).to_f : 0.to_f
		porcentaje_cumplimiento = "#{(porcentaje*100).round(2)}%"
	end

	def ultimo_dato_anual
		da = dato_anual_contribuyentes.where.not(periodo: nil).order(periodo: :desc)
		da = dato_anual_contribuyentes.order(id: :desc) if da.size == 0
		da.first
	end

	def clonar_con_relaciones
		copia_contribuyente = self.dup
		copia_contribuyente.contribuyente_id = self.id
		copia_contribuyente.save(validate: false)
		self.dato_anual_contribuyentes.each{|r| 
			rc = r.dup
			rc.contribuyente_id = copia_contribuyente.id
			rc.save
		}
		self.establecimiento_contribuyentes.each{|r| 
			rc = r.dup
			rc.establecimiento_contribuyente_id = r.id
			rc.contribuyente_id = copia_contribuyente.id
			rc.save
		}
		self.actividad_economica_contribuyentes.each{|r| 
			rc = r.dup
			rc.contribuyente_id = copia_contribuyente.id
			rc.save
		}
		copia_contribuyente
	end

	def confirmar_temporal
		if self.contribuyente_id.nil?
			# Es nuevo
			contribuyente_final = self
			contribuyente_final.temporal = false
			contribuyente_final.flujo_id = nil
			contribuyente_final.save
		else
			# Se editó uno existente
			contribuyente_final = Contribuyente.find(self.contribuyente_id)

			# Primero los valores del padre
			contribuyente_final.razon_social = self.razon_social
			contribuyente_final.save(validate: false)

			# Después los hijos
			# Actividades económicas se reemplazan completo
			contribuyente_final.actividad_economica_contribuyentes.delete_all
			self.actividad_economica_contribuyentes.each do |r|
				rc = r.dup
				rc.contribuyente_id = self.contribuyente_id
				rc.save
			end

			# Establecimientos se reemplazan los datos de originales
			# Primero elimino los que en temporal se eliminaron, protegiendo los referenciados en adhesion_elementos
			establecimientos_ids = self.establecimiento_contribuyentes.pluck(:establecimiento_contribuyente_id).compact

			candidatos_a_eliminar = contribuyente_final.establecimiento_contribuyentes
												 .where(contribuyente_id: self.contribuyente_id)
			candidatos_a_eliminar = candidatos_a_eliminar.where.not(id: establecimientos_ids) if establecimientos_ids.any?

			ids_con_adhesiones = AdhesionElemento.where(
				establecimiento_contribuyente_id: candidatos_a_eliminar.select(:id)
			).distinct.pluck(:establecimiento_contribuyente_id)

			candidatos_a_eliminar.where.not(id: ids_con_adhesiones).destroy_all

			# Precargar establecimientos originales en memoria para evitar N+1
			originales_por_id = EstablecimientoContribuyente.where(id: establecimientos_ids).index_by(&:id)

			# Después actualizo los valores de los originales o reasigno los nuevos
			self.establecimiento_contribuyentes.each do |ect|
				if ect.establecimiento_contribuyente_id.nil?
					# Si es nulo es porque es nuevo
					ect.contribuyente_id = self.contribuyente_id
					ect.save
				else
					# Si no es nulo se actualiza el original
					ec = originales_por_id[ect.establecimiento_contribuyente_id]
					next unless ec

					ec.casa_matriz = ect.casa_matriz
					ec.direccion = ect.direccion
					ec.ciudad = ect.ciudad
					ec.pais_id = ect.pais_id
					ec.region_id = ect.region_id
					ec.comuna_id = ect.comuna_id
					ec.save
				end
			end

			contribuyente_final.reload
		end

		contribuyente_final
	end

	def elementos_certificados
		elementos_certificados = []
		rut_normalizado = "#{self.rut}-#{self.dv}".to_s.gsub("k", "K").gsub(".", "")
		persona_ids = personas.pluck(:id)
		return elementos_certificados if persona_ids.empty?

		dir_principal = direccion_principal
		region_nombre = dir_principal&.comuna&.provincia&.region&.nombre
		comuna_nombre = dir_principal&.comuna&.nombre

		AdhesionElemento
			.includes(:alcance, adhesion: { flujo: { manifestacion_de_interes: :informe_acuerdo } })
			.where(persona_id: persona_ids)
			.find_each do |adhesion_elemento|
			rut_elemento = adhesion_elemento.fila[:rut_institucion].to_s.gsub("k", "K").gsub(".", "")
			next unless rut_elemento == rut_normalizado

			flujo = adhesion_elemento.adhesion&.flujo
			next unless flujo

			manif_de_interes = flujo.manifestacion_de_interes
			auditorias = Auditoria.where(flujo_id: flujo.id).order(plazo_cierre: :desc)
			niveles = {}

			auditorias.each do |aud|
				fecha_certificacion = "Pendiente"
				vigencia_certificacion = "Pendiente"
				vigente = false

				fecha_ceremonia = manif_de_interes&.ceremonia_certificacion_fecha
				fecha_ceremonia = manif_de_interes&.ceremonia_certificacion_fecha_hora if fecha_ceremonia.blank?

				if aud.con_certificacion
					if !fecha_ceremonia.blank?
						auditoria_elementos = aud.auditoria_elementos.where(adhesion_elemento_id: adhesion_elemento.id)

						if auditoria_elementos.exists? && adhesion_elemento.calcula_porcentaje_cumplimiento(aud, true) == 1
							_fecha_cert = auditoria_elementos.where.not(aprobacion_fecha: nil).order(aprobacion_fecha: :asc).last&.aprobacion_fecha
							if aud.con_validacion
								_fecha_cert = AuditoriaValidacion.where(auditoria_id: aud.id).order(updated_at: :desc).pick(:updated_at)
							end

							if !_fecha_cert.blank?
								vigencia_final = manif_de_interes&.informe_acuerdo&.vigencia_certificacion_final
								tiempo = aud.final ? vigencia_final : (aud.plazo.presence || vigencia_final)

								tiempo_calculado = if tiempo.blank?
									aud.plazo.presence || 12
								else
									tiempo * 12
								end

								_vigencia_certificacion = _fecha_cert + tiempo_calculado.months

								fecha_certificacion = _fecha_cert.strftime("%F")
								vigencia_certificacion = _vigencia_certificacion.strftime("%F")
								vigente = _vigencia_certificacion >= Date.today

								nivel = adhesion_elemento.cumple_nivel(aud)
								if !nivel.nil?
									_tiempo = nivel.plazo.presence || aud.plazo.presence || vigencia_final || 1
									_tiempo_calculado_nivel = _tiempo * 12
									_vigencia_certificacion_nivel = _fecha_cert + _tiempo_calculado_nivel.months
									vigencia_certificacion_nivel = _vigencia_certificacion_nivel.strftime("%F")
									vigente_nivel = _vigencia_certificacion_nivel >= Date.today

									unless niveles.key?(nivel.id)
										niveles[nivel.id] = {
											aud_nivel: nivel,
											auditoria: aud,
											fecha_certificacion: fecha_certificacion,
											vigencia_certificacion: vigencia_certificacion_nivel,
											vigente: vigente_nivel
										}
									end
								end
							end
						end
					end

					elementos_certificados << {
						auditoria_id: aud.id,
						auditoria_nombre: aud.nombre,
						tipo_elemento: adhesion_elemento.alcance&.nombre,
						id_elemento: adhesion_elemento.id,
						nombre_elemento: adhesion_elemento.nombre_del_elemento_v2,
						fecha_certificacion: fecha_certificacion,
						con_extension: "No",
						vigencia_certificacion: vigencia_certificacion,
						nombre_acuerdo: manif_de_interes&.nombre_acuerdo,
						nombre_estandar: nil,
						nombre_institucion: self.razon_social,
						rut_institucion: adhesion_elemento.fila[:rut_institucion],
						region: region_nombre,
						comuna: comuna_nombre,
						vigente: vigente,
						nivel_id: nil
					}
				end
			end

			niveles.each do |nivel_id, data|
				elementos_certificados << {
					auditoria_id: data[:auditoria].id,
					auditoria_nombre: data[:auditoria].nombre,
					tipo_elemento: adhesion_elemento.alcance&.nombre,
					id_elemento: adhesion_elemento.id,
					nombre_elemento: adhesion_elemento.nombre_del_elemento_v2,
					fecha_certificacion: data[:fecha_certificacion],
					con_extension: "No",
					vigencia_certificacion: data[:vigencia_certificacion],
					nombre_acuerdo: flujo.nombre_instrumento,
					nombre_estandar: "#{data[:aud_nivel].estandar_nivel.estandar_homologacion.nombre}-#{data[:aud_nivel].estandar_nivel.nombre}",
					nombre_institucion: self.razon_social,
					rut_institucion: adhesion_elemento.fila[:rut_institucion],
					region: region_nombre,
					comuna: comuna_nombre,
					vigente: data[:vigente],
					nivel_id: nivel_id
				}
			end
		end

		elementos_certificados
	end

	def self.obtener_tamano_empresas(rut)
		select('contribuyentes.id, tamano_contribuyentes.id AS tamano_contribuyente_id, tamano_contribuyentes.nombre AS tamano_contribuyente_nombre')
			.joins(dato_anual_contribuyentes: { rango_venta_contribuyente: :tamano_contribuyente })
			.where(contribuyentes: { rut: rut })
	end

	def rut=(valor)
		if valor != ""
			valor = valor.to_s
			valor = valor.gsub('.', '')
			valor = valor.split('-').first
			valor = valor.gsub(/[^\d]/, '')
		end
		super(valor)
	end
end