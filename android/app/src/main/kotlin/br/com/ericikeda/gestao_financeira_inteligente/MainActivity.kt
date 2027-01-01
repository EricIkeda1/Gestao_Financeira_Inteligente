package br.com.ericikeda.gestao_financeira_inteligente

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.OpenableColumns
import android.provider.Settings
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

/**
 * Serviços para o Dart: instalar a atualização baixada e avisar das próximas
 * (`lib/dados/atualizacao.dart`), entregar a planilha que outro app
 * compartilhou (`lib/importacao/arquivo.dart`), exportar (`Exportacao.kt`) e
 * receber a volta do login com o Google (`lib/dados/google.dart`).
 */
class MainActivity : FlutterActivity() {
    /** Pedido de outro app que ainda não foi entregue. */
    private var compartilhado: Intent? = null

    /** Endereço com que o navegador abriu o app depois do login com o Google. */
    private var retornoDoGoogle: String? = null

    /** A pessoa tocou na notificação de versão nova. */
    private var atualizacaoPedida = false

    private val exportacao by lazy { Exportacao(this) }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Reaberto pela lista de apps recentes, o pedido antigo vem de novo.
        val repetido = intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0
        if (savedInstanceState == null && !repetido) guardar(intent)
        AvisoDeVersao.limpar(this)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        guardar(intent)
    }

    private fun guardar(intent: Intent) {
        val endereco = intent.data
        if (intent.action == Intent.ACTION_VIEW && endereco != null && endereco.scheme != "content") {
            retornoDoGoogle = endereco.toString()
        } else if (intent.action == Intent.ACTION_SEND || intent.action == Intent.ACTION_VIEW) {
            compartilhado = intent
        }
        if (intent.action == AvisoDeVersao.ABRIR) atualizacaoPedida = true
    }

    /** Lê fora da tela principal: o arquivo pode estar na nuvem. */
    private fun entregar(resposta: MethodChannel.Result) {
        val pedido = compartilhado ?: return resposta.success(null)
        compartilhado = null
        Thread {
            val arquivo = try {
                ler(pedido)
            } catch (erro: Exception) {
                null
            }
            runOnUiThread { resposta.success(arquivo) }
        }.start()
    }

    private fun ler(pedido: Intent): Map<String, Any>? {
        @Suppress("DEPRECATION")
        val endereco: Uri? =
            if (pedido.action == Intent.ACTION_VIEW) pedido.data
            else pedido.getParcelableExtra(Intent.EXTRA_STREAM)
        if (endereco == null) {
            val texto = pedido.getStringExtra(Intent.EXTRA_TEXT) ?: return null
            return mapOf("nome" to "Texto compartilhado", "bytes" to texto.toByteArray())
        }
        val nome = contentResolver
            .query(endereco, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
            ?.use { if (it.moveToFirst()) it.getString(0) else null }
        val bytes = contentResolver.openInputStream(endereco)?.use { it.readBytes() } ?: return null
        return mapOf("nome" to (nome ?: "Planilha"), "bytes" to bytes)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "gestao/arquivo")
            .setMethodCallHandler { chamada, resposta ->
                if (chamada.method == "pegar") entregar(resposta) else resposta.notImplemented()
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "gestao/entrar")
            .setMethodCallHandler { chamada, resposta ->
                if (chamada.method == "retorno") {
                    resposta.success(retornoDoGoogle)
                    retornoDoGoogle = null
                } else {
                    resposta.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "gestao/exportar")
            .setMethodCallHandler(exportacao::atender)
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
                        "agendar" -> {
                            AvisoDeVersao.agendar(this, chamada.arguments<Map<String, String>>()!!)
                            if (AvisoDeVersao.ligado(this)) pedirPermissao()
                            resposta.success(null)
                        }
                        "avisosLigados" -> resposta.success(
                            AvisoDeVersao.ligado(this) &&
                                NotificationManagerCompat.from(this).areNotificationsEnabled()
                        )
                        "ligarAvisos" -> {
                            val ligado = chamada.arguments as Boolean
                            AvisoDeVersao.ligar(this, ligado)
                            if (ligado) liberarNotificacoes()
                            resposta.success(null)
                        }
                        "pedida" -> {
                            resposta.success(atualizacaoPedida)
                            atualizacaoPedida = false
                        }
                        else -> resposta.notImplemented()
                    }
                } catch (erro: Exception) {
                    resposta.error("atualizacao", erro.message, null)
                }
            }
    }

    @Deprecated("O FlutterActivity ainda usa este")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        @Suppress("DEPRECATION")
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == Exportacao.PEDIDO) exportacao.escolhida(resultCode, data)
    }

    /** O Android 13 exige permissão para notificar. Pergunta uma vez só. */
    private fun pedirPermissao() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return
        val permissao = Manifest.permission.POST_NOTIFICATIONS
        val guardado = getSharedPreferences(AvisoDeVersao.GUARDADO, MODE_PRIVATE)
        if (checkSelfPermission(permissao) == PackageManager.PERMISSION_GRANTED ||
            guardado.getBoolean("permissao_pedida", false)
        ) {
            return
        }
        guardado.edit().putBoolean("permissao_pedida", true).apply()
        requestPermissions(arrayOf(permissao), 1)
    }

    /** Bloqueadas no Android, só a pessoa pode liberar: abre a tela certa. */
    private fun liberarNotificacoes() {
        if (NotificationManagerCompat.from(this).areNotificationsEnabled()) return
        startActivity(
            Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                .putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
        )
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

/** Só dá acesso às pastas da atualização e do arquivo exportado (res/xml/atualizacao.xml). */
class ArquivoDaAtualizacao : FileProvider()
