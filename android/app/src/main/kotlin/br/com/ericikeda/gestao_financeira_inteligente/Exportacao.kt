package br.com.ericikeda.gestao_financeira_inteligente

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.ClipData
import android.content.ComponentName
import android.content.Intent
import android.net.Uri
import androidx.core.content.FileProvider
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File

/** Manda o arquivo exportado para outro app ou salva no aparelho (`lib/exportacao/entrega.dart`). */
class Exportacao(private val tela: Activity) {
    private val pasta = File(tela.cacheDir, "exportacao")
    private var esperando: MethodChannel.Result? = null

    fun atender(chamada: MethodCall, resposta: MethodChannel.Result) {
        try {
            when (chamada.method) {
                "destinos" -> resposta.success(destinos())
                "entregar" -> {
                    val arquivo = gravar(chamada.argument("nome")!!, chamada.argument("bytes")!!)
                    val mime = chamada.argument<String>("mime")!!
                    val destino = chamada.argument<String>("destino")!!
                    if (destino == "salvar") {
                        salvar(arquivo, mime)
                        esperando = resposta
                    } else {
                        enviar(arquivo, mime, destino)
                        resposta.success(true)
                    }
                }
                else -> resposta.notImplemented()
            }
        } catch (erro: Exception) {
            resposta.error("exportar", erro.message, null)
        }
    }

    /** Fica só o último: são dados financeiros. */
    private fun gravar(nome: String, bytes: ByteArray): File {
        pasta.deleteRecursively()
        pasta.mkdirs()
        return File(pasta, nome).apply { writeBytes(bytes) }
    }

    private fun instalado(destino: String) =
        PACOTES[destino]?.firstOrNull { tela.packageManager.getLaunchIntentForPackage(it) != null }

    private fun destinos() = PACOTES.keys.filter { instalado(it) != null } +
        listOf("email").filter { TIPOS.any { tipo -> telasDeEmail(tipo).isNotEmpty() } }

    /** Telas que recebem anexo, só dos apps que também abrem um "mailto:". */
    @Suppress("DEPRECATION")
    private fun telasDeEmail(tipo: String): List<ComponentName> {
        val apps = tela.packageManager
            .queryIntentActivities(Intent(Intent.ACTION_SENDTO, Uri.parse("mailto:")), 0)
            .map { it.activityInfo.packageName }
        return tela.packageManager
            .queryIntentActivities(Intent(Intent.ACTION_SEND).setType(tipo), 0)
            .map { it.activityInfo }
            .filter { it.packageName in apps && it.packageName != tela.packageName }
            .distinctBy { it.packageName }
            .map { ComponentName(it.packageName, it.name) }
    }

    private fun enviar(arquivo: File, mime: String, destino: String) {
        val endereco = FileProvider.getUriForFile(tela, "${tela.packageName}.atualizacao", arquivo)
        fun pedido(tipo: String) = Intent(Intent.ACTION_SEND)
            .setType(tipo)
            .putExtra(Intent.EXTRA_STREAM, endereco)
            .putExtra(Intent.EXTRA_SUBJECT, arquivo.nameWithoutExtension)
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            .apply { clipData = ClipData.newRawUri(arquivo.name, endereco) }

        // Nem todo app diz que aceita SQLite; quase todos aceitam "qualquer arquivo".
        val tipos = listOf(mime) + TIPOS
        if (destino == "email") {
            for (tipo in tipos) {
                val emails = telasDeEmail(tipo).map { pedido(tipo).setComponent(it) }
                if (emails.isEmpty()) continue
                if (emails.size == 1) return tela.startActivity(emails.single())
                // Mais de um app de e-mail: a pessoa escolhe entre eles.
                return tela.startActivity(
                    Intent.createChooser(emails.first(), null)
                        .putExtra(Intent.EXTRA_INITIAL_INTENTS, emails.drop(1).toTypedArray())
                )
            }
        }
        val pacote = instalado(destino)
        if (pacote != null) {
            for (tipo in tipos) {
                try {
                    return tela.startActivity(pedido(tipo).setPackage(pacote))
                } catch (erro: ActivityNotFoundException) {
                    continue
                }
            }
        }
        // O próprio app também recebe planilhas; aqui ele não faz sentido na lista.
        val eu = arrayOf(ComponentName(tela, MainActivity::class.java))
        tela.startActivity(
            Intent.createChooser(pedido(mime), null).putExtra(Intent.EXTRA_EXCLUDE_COMPONENTS, eu)
        )
    }

    private fun salvar(arquivo: File, mime: String) {
        @Suppress("DEPRECATION")
        tela.startActivityForResult(
            Intent(Intent.ACTION_CREATE_DOCUMENT)
                .addCategory(Intent.CATEGORY_OPENABLE)
                .setType(mime)
                .putExtra(Intent.EXTRA_TITLE, arquivo.name),
            PEDIDO
        )
    }

    /** A pessoa escolheu a pasta, ou desistiu. */
    fun escolhida(codigo: Int, dados: Intent?) {
        val resposta = esperando
        esperando = null
        val destino = dados?.data?.takeIf { codigo == Activity.RESULT_OK }
            ?: return resposta?.success(false) ?: Unit
        // Se o Android fechou o app enquanto a pessoa escolhia, o arquivo ainda está na pasta.
        Thread {
            val erro = try {
                val arquivo = pasta.listFiles()!!.single()
                tela.contentResolver.openOutputStream(destino)!!.use { saida ->
                    arquivo.inputStream().use { it.copyTo(saida) }
                }
                null
            } catch (erro: Exception) {
                erro
            }
            tela.runOnUiThread {
                if (erro == null) resposta?.success(true)
                else resposta?.error("exportar", erro.message, null)
            }
        }.start()
    }

    companion object {
        const val PEDIDO = 4180
        private val TIPOS = listOf("application/octet-stream", "*/*")
        private val PACOTES = mapOf(
            "whatsapp" to listOf("com.whatsapp", "com.whatsapp.w4b"),
            "drive" to listOf("com.google.android.apps.docs")
        )
    }
}
