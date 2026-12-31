package br.com.ericikeda.gestao_financeira_inteligente

import android.content.Intent
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

/** Entrega ao instalador do Android o APK baixado por `lib/dados/atualizacao.dart`. */
class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "gestao/atualizacao")
            .setMethodCallHandler { chamada, resposta ->
                try {
                    when (chamada.method) {
                        "pasta" -> resposta.success(
                            File(cacheDir, "atualizacao").apply { mkdirs() }.path
                        )
                        "instalar" -> {
                            instalar(File(chamada.arguments as String))
                            resposta.success(null)
                        }
                        else -> resposta.notImplemented()
                    }
                } catch (erro: Exception) {
                    resposta.error("atualizacao", erro.message, null)
                }
            }
    }

    private fun instalar(apk: File) {
        val endereco = FileProvider.getUriForFile(this, "$packageName.atualizacao", apk)
        startActivity(
            Intent(Intent.ACTION_VIEW)
                .setDataAndType(endereco, "application/vnd.android.package-archive")
                .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
        )
    }
}

/** Só dá acesso à pasta da atualização (res/xml/atualizacao.xml). */
class ArquivoDaAtualizacao : FileProvider()
