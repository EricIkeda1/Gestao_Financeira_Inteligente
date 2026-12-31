package br.com.ericikeda.gestao_financeira_inteligente

import android.annotation.SuppressLint
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import androidx.core.app.NotificationChannelCompat
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.pm.PackageInfoCompat
import androidx.work.Constraints
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.NetworkType
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.Worker
import androidx.work.WorkerParameters
import androidx.work.workDataOf
import java.net.HttpURLConnection
import java.net.URL
import java.util.concurrent.TimeUnit
import org.json.JSONObject

/**
 * Notificação do Android quando sai uma versão nova, mesmo com o app fechado.
 * O sistema chama [doWork] de tempos em tempos; não há servidor de push.
 */
class AvisoDeVersao(contexto: Context, parametros: WorkerParameters) :
    Worker(contexto, parametros) {

    override fun doWork(): Result {
        val versao = try {
            baixar(inputData.getString(ENDERECO) ?: return Result.failure())
        } catch (erro: Exception) {
            // Sem internet ou resposta estranha: fica para a próxima vez.
            return Result.success()
        }
        val numero = versao.getInt("numero")
        val contexto = applicationContext
        val pacote = contexto.packageManager.getPackageInfo(contexto.packageName, 0)
        val guardado = contexto.getSharedPreferences(GUARDADO, Context.MODE_PRIVATE)
        val novidade = numero > PackageInfoCompat.getLongVersionCode(pacote)
        // Cada versão avisa uma vez só.
        if (novidade && numero > guardado.getInt(AVISADA, 0) && avisar(versao.getString("nome"))) {
            guardado.edit().putInt(AVISADA, numero).apply()
        }
        return Result.success()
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
    private fun avisar(nome: String): Boolean {
        val contexto = applicationContext
        val avisos = NotificationManagerCompat.from(contexto)
        if (!avisos.areNotificationsEnabled()) return false
        avisos.createNotificationChannel(
            NotificationChannelCompat.Builder(CANAL, NotificationManagerCompat.IMPORTANCE_DEFAULT)
                .setName(inputData.getString(NOME_DO_CANAL) ?: CANAL)
                .build()
        )
        val abrir = Intent(contexto, MainActivity::class.java)
            .setAction(ABRIR)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        avisos.notify(
            NOTIFICACAO,
            NotificationCompat.Builder(contexto, CANAL)
                .setSmallIcon(R.drawable.ic_notificacao)
                .setColor(0xFF7C22E6.toInt())
                .setContentTitle("${inputData.getString(TITULO)} $nome")
                .setContentText(inputData.getString(TEXTO))
                .setAutoCancel(true)
                .setContentIntent(
                    PendingIntent.getActivity(
                        contexto,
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
        private const val TAREFA = "aviso_de_versao"
        private const val ENDERECO = "endereco"
        private const val TITULO = "titulo"
        private const val TEXTO = "texto"
        private const val NOME_DO_CANAL = "canal"

        /** Os textos vêm do Dart, no idioma escolhido no app. */
        fun agendar(contexto: Context, textos: Map<String, Any?>) {
            val pedido = PeriodicWorkRequestBuilder<AvisoDeVersao>(1, TimeUnit.HOURS)
                .setConstraints(
                    Constraints.Builder().setRequiredNetworkType(NetworkType.CONNECTED).build()
                )
                .setInputData(workDataOf(*textos.toList().toTypedArray()))
                .build()
            WorkManager.getInstance(contexto)
                .enqueueUniquePeriodicWork(TAREFA, ExistingPeriodicWorkPolicy.UPDATE, pedido)
        }

        fun cancelar(contexto: Context) {
            WorkManager.getInstance(contexto).cancelUniqueWork(TAREFA)
        }

        fun limpar(contexto: Context) {
            NotificationManagerCompat.from(contexto).cancel(NOTIFICACAO)
        }
    }
}
