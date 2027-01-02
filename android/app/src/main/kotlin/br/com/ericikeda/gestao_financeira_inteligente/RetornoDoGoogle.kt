package br.com.ericikeda.gestao_financeira_inteligente

import android.app.Activity
import android.content.Intent
import android.os.Bundle

/**
 * O navegador abre esta tela invisível depois do login com o Google. Ela guarda o
 * endereço para o Dart (`lib/dados/google.dart`) e mostra o app que já estava
 * aberto. Se o navegador abrisse o app direto, o Android poderia criar uma segunda
 * cópia dele.
 */
class RetornoDoGoogle : Activity() {
    override fun onCreate(guardado: Bundle?) {
        super.onCreate(guardado)
        endereco = intent.dataString
        startActivity(
            Intent(this, MainActivity::class.java)
                .setAction(Intent.ACTION_MAIN)
                .addCategory(Intent.CATEGORY_LAUNCHER)
                .addFlags(
                    Intent.FLAG_ACTIVITY_NEW_TASK or
                        Intent.FLAG_ACTIVITY_CLEAR_TOP or
                        Intent.FLAG_ACTIVITY_SINGLE_TOP
                )
        )
        finish()
    }

    companion object {
        private var endereco: String? = null

        /** Só entrega uma vez. */
        fun pegar(): String? = endereco.also { endereco = null }
    }
}
