package br.com.ericikeda.gestao_financeira_inteligente

import android.app.job.JobInfo
import android.app.job.JobParameters
import android.app.job.JobScheduler
import android.app.job.JobService
import android.content.ComponentName
import android.content.Context
import android.os.Handler
import android.os.Looper
import android.util.Log
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel
import java.io.File

/**
 * Envia o que foi lançado sem internet assim que ela volta, mesmo com o app fechado.
 * Quem sabe enviar é o Dart: com o app aberto, pede para ele; fechado, liga só a parte
 * sem tela (`enviarPendentes`, em `lib/main.dart`).
 */
class EnvioPendente : JobService() {
    private var parametros: JobParameters? = null
    private var motor: FlutterEngine? = null

    override fun onStartJob(parametros: JobParameters): Boolean {
        this.parametros = parametros
        atual = this
        val app = canalDoApp
        if (app == null) ligarSemTela() else pedirAoApp(app)
        return true
    }

    override fun onStopJob(parametros: JobParameters): Boolean {
        // O Android encerrou antes do fim: tenta mais tarde. Repetir não duplica.
        desligar()
        return true
    }

    private fun pedirAoApp(app: MethodChannel) =
        app.invokeMethod("enviar", null, object : MethodChannel.Result {
            override fun success(falta: Any?) = terminar(falta == true)
            override fun error(codigo: String, mensagem: String?, detalhes: Any?) = terminar(true)
            override fun notImplemented() = terminar(true)
        })

    private fun ligarSemTela() {
        val carregador = FlutterInjector.instance().flutterLoader()
        carregador.startInitialization(applicationContext)
        carregador.ensureInitializationComplete(applicationContext, null)
        val novo = FlutterEngine(applicationContext)
        motor = novo
        canal(applicationContext, novo) { falta ->
            // Depois da resposta, para não desligar o motor no meio dela.
            Handler(Looper.getMainLooper()).post { terminar(falta) }
        }
        novo.dartExecutor.executeDartEntrypoint(
            DartExecutor.DartEntrypoint(carregador.findAppBundlePath(), "enviarPendentes")
        )
    }

    private fun terminar(falta: Boolean) {
        val terminado = parametros ?: return
        Log.i("EnvioPendente", if (falta) "ainda falta" else "tudo enviado")
        desligar()
        jobFinished(terminado, falta)
    }

    private fun desligar() {
        parametros = null
        motor?.destroy()
        motor = null
        if (atual === this) atual = null
    }

    companion object {
        /** Número da tarefa; o teste do GitHub Actions também usa. */
        private const val TAREFA = 2
        private var canalDoApp: MethodChannel? = null
        private var atual: EnvioPendente? = null

        /** Os dois não podem mexer na fila ao mesmo tempo: quem está com a tela ganha. */
        fun appAbriu(contexto: Context, motor: FlutterEngine) {
            atual?.terminar(true)
            canalDoApp = canal(contexto.applicationContext, motor) {}
        }

        fun appFechou() {
            canalDoApp = null
        }

        private fun canal(contexto: Context, motor: FlutterEngine, aoTerminar: (Boolean) -> Unit) =
            MethodChannel(motor.dartExecutor.binaryMessenger, "gestao/envio").apply {
                setMethodCallHandler { chamada, resposta ->
                    when (chamada.method) {
                        // Fora do backup do Android: são dados financeiros.
                        "pasta" -> resposta.success(File(contexto.noBackupFilesDir, "offline").path)
                        "agendar" -> {
                            agendar(contexto)
                            resposta.success(null)
                        }
                        "terminou" -> {
                            resposta.success(null)
                            aoTerminar(chamada.arguments == true)
                        }
                        else -> resposta.notImplemented()
                    }
                }
            }

        private fun agendar(contexto: Context) {
            val agenda = contexto.getSystemService(JobScheduler::class.java)
            if (agenda.getPendingJob(TAREFA) != null) return
            agenda.schedule(
                JobInfo.Builder(TAREFA, ComponentName(contexto, EnvioPendente::class.java))
                    .setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY)
                    .setBackoffCriteria(30_000, JobInfo.BACKOFF_POLICY_LINEAR)
                    // Continua valendo depois de reiniciar o celular.
                    .setPersisted(true)
                    .build()
            )
        }
    }
}
