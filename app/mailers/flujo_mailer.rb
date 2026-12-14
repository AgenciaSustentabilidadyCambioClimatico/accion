class FlujoMailer < ApplicationMailer
  def enviar(titulo, cuerpo, email, registro = nil)
    destinatarios = Array(email)
                      .compact_blank
                      .map(&:strip)
                      .grep(URI::MailTo::EMAIL_REGEXP)
                      
    if destinatarios.empty?
      Rails.logger.warn("[FlujoMailer#enviar] Omitido por falta de destinatario válido. Asunto: #{titulo}")
      return
    end

    @message = cuerpo
    @registro = registro
    mail(to: destinatarios, subject: titulo)
  end
end
