package br.com.ericikeda.gestao_financeira_inteligente

import android.app.Activity
import android.content.Intent
import com.google.mlkit.common.MlKitException
import com.google.mlkit.vision.barcode.common.Barcode
import com.google.mlkit.vision.codescanner.GmsBarcodeScannerOptions
import com.google.mlkit.vision.codescanner.GmsBarcodeScanning
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/** Lê o QR Code da nota fiscal e busca os itens (`lib/notas/leitor.dart`). */
class LeitorDeNota(private val tela: Activity) {
    private var esperando: MethodChannel.Result? = null

    fun atender(chamada: MethodCall, resposta: MethodChannel.Result) {
        try {
            when (chamada.method) {
                "camera" -> camera(resposta)
                "pagina" -> {
                    val pedido = Intent(tela, PaginaDaNota::class.java)
                    for (nome in PaginaDaNota.DADOS) {
                        pedido.putExtra(nome, chamada.argument<String>(nome))
                    }
                    @Suppress("DEPRECATION")
                    tela.startActivityForResult(pedido, PEDIDO)
                    esperando = resposta
                }
                else -> resposta.notImplemented()
            }
        } catch (erro: Exception) {
            resposta.error("nota", erro.message, null)
        }
    }

    /** O leitor é do próprio Google: o app não precisa de permissão para a câmera. */
    private fun camera(resposta: MethodChannel.Result) {
        val opcoes = GmsBarcodeScannerOptions.Builder()
            .setBarcodeFormats(Barcode.FORMAT_QR_CODE)
            .enableAutoZoom()
            .build()
        GmsBarcodeScanning.getClient(tela, opcoes).startScan()
            .addOnSuccessListener { resposta.success(it.rawValue) }
            .addOnCanceledListener { resposta.success(null) }
            .addOnFailureListener { erro ->
                val baixando = (erro as? MlKitException)?.errorCode == MlKitException.UNAVAILABLE
                resposta.error(if (baixando) "baixando" else "camera", erro.message, null)
            }
    }

    fun terminou(codigo: Int, dados: Intent?) {
        esperando?.success(
            if (codigo == Activity.RESULT_OK) dados?.getStringExtra(PaginaDaNota.NOTA) else null
        )
        esperando = null
    }

    companion object {
        const val PEDIDO = 4181
    }
}
