package br.com.ericikeda.gestao_financeira_inteligente

import android.annotation.SuppressLint
import android.app.PendingIntent
import android.app.job.JobInfo
import android.app.job.JobParameters
import android.app.job.JobScheduler
import android.app.job.JobService
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.PersistableBundle
import android.util.Log
import androidx.core.app.NotificationChannelCompat
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.pm.PackageInfoCompat
import java.net.HttpURLConnection
import java.net.URL
import org.json.JSONObject

/**
 * Notificação do Android quando sai uma versão nova, mesmo com o app fechado.
 * O sistema chama [onStartJob] de tempos em tempos; não há servidor de push.
 *
 * Usa o JobScheduler do próprio Android, e não a biblioteca WorkManager: na
 * versão compactada ela perdia uma classe, e o app fechava ao abrir.
 */
class AvisoDeVersao : JobService() {

    override fun onStartJob(parametros: JobParameters): Boolean {
        Thread {
            try {
                conferir(parametros.extras)
            } catch (erro: Exception) {
                // Sem internet ou resposta estranha: fica para a próxima vez.
                Log.w("AvisoDeVersao", erro)
            }
            jobFinished(parametros, false)
        }.start()
        return true
    }

    override fun onStopJob(parametros: JobParameters): Boolean = false

    private fun conferir(textos: PersistableBundle) {
        val versao = baixar(textos.getString(ENDERECO) ?: return)
        val numero = versao.getInt("numero")
        val instalada =
            PackageInfoCompat.getLongVersionCode(packageManager.getPackageInfo(packageName, 0))
        val guardado = getSharedPreferences(GUARDADO, MODE_PRIVATE)
        // Cada versão avisa uma vez só.
        if (numero <= instalada || numero <= guardado.getInt(AVISADA, 0)) return
        if (avisar(textos, versao.getString("nome"))) {
            guardado.edit().putInt(AVISADA, numero).apply()
        }
    }

    private fun baixar(endereco: String): JSONObject {
        val conexao = URL(endereco).openConnection() as HttpURLConnection
        conexao.connectTimeout = 15_000
        conexao.readTimeout = 15_000
        try {
            return JSONObject(conexao.inputStream.bufferedReader().use { it.readText() })
        } finally {
            conexao.disconnect()
        }
    }

    // areNotificationsEnabled já inclui a permissão do Android 13.
    @SuppressLint("MissingPermission")
    private fun avisar(textos: PersistableBundle, nome: String): Boolean {
        val avisos = NotificationManagerCompat.from(this)
        if (!avisos.areNotificationsEnabled()) return false
        avisos.createNotificationChannel(
            NotificationChannelCompat.Builder(CANAL, NotificationManagerCompat.IMPORTANCE_DEFAULT)
                .setName(textos.getString(NOME_DO_CANAL) ?: CANAL)
                .build()
        )
        val abrir = Intent(this, MainActivity::class.java)
            .setAction(ABRIR)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        avisos.notify(
            NOTIFICACAO,
            NotificationCompat.Builder(this, CANAL)
                .setSmallIcon(R.drawable.ic_notificacao)
                .setColor(0xFF7C22E6.toInt())
                .setContentTitle("${textos.getString(TITULO)} $nome")
                .setContentText(textos.getString(TEXTO))
                .setAutoCancel(true)
                .setContentIntent(
                    PendingIntent.getActivity(
                        this,
                        0,
                        abrir,
                        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
                    )
                )
                .build()
        )
        return true
    }

    companion object {
        /** Ação do toque na notificação, lida pela MainActivity. */
        const val ABRIR = "gestao.ABRIR_ATUALIZACAO"
        const val GUARDADO = "atualizacao"
        private const val AVISADA = "avisada"
        private const val CANAL = "atualizacoes"
        private const val NOTIFICACAO = 1

        /** Número da tarefa; o teste do GitHub Actions também usa. */
        private const val TAREFA = 1
        private const val UMA_HORA = 60 * 60 * 1000L
        private const val ENDERECO = "endereco"
        private const val TITULO = "titulo"
        private const val TEXTO = "texto"
        private const val NOME_DO_CANAL = "canal"

        /** Os textos vêm do Dart, no idioma escolhido no app. */
        fun agendar(contexto: Context, textos: Map<String, String>) {
            val agenda = contexto.getSystemService(JobScheduler::class.java)
            // Reagendar a cada abertura adiaria a próxima conferência.
            val atual = agenda.getPendingJob(TAREFA)
            if (atual != null && textos.all { atual.extras.getString(it.key) == it.value }) return
            val extras = PersistableBundle()
            textos.forEach { extras.putString(it.key, it.value) }
            agenda.schedule(
                JobInfo.Builder(TAREFA, ComponentName(contexto, AvisoDeVersao::class.java))
                    .setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY)
                    .setPeriodic(UMA_HORA)
                    // Continua valendo depois de reiniciar o celular.
                    .setPersisted(true)
                    .setExtras(extras)
                    .build()
            )
        }

        fun limpar(contexto: Context) {
            NotificationManagerCompat.from(contexto).cancel(NOTIFICACAO)
        }
    }
}
