package com.port443.kaal

import androidx.annotation.RequiresApi
import androidx.appfunctions.AppFunctionDeclaration
import androidx.appfunctions.AppFunctionInvalidArgumentException
import androidx.appfunctions.AppFunctionService
import androidx.appfunctions.AppFunctionServiceEntryPoint

/** What Gemini can do in TaskEra. */
@RequiresApi(36)
@AppFunctionServiceEntryPoint(
    serviceName = "TaskEraFunctionService",
    appFunctionXmlFileName = "taskera_functions",
)
abstract class BaseTaskEraFunctionService : AppFunctionService() {
    /**
     * Adds a task to the user's TaskEra to-do list. The task shows in the app the next time it opens.
     *
     * @param title What the task is, for example "Call the bank".
     * @return A short confirmation.
     */
    @AppFunctionDeclaration(isDescribedByKDoc = true)
    suspend fun addTask(title: String): String {
        val text = title.trim()
        if (text.isEmpty()) throw AppFunctionInvalidArgumentException("A task needs a title.")
        VoiceStore.addTask(this, text)
        return "Added $text."
    }

    /**
     * Lists the tasks the user should do next in TaskEra, most important first.
     *
     * @return Up to three task titles. Empty when nothing is queued.
     */
    @AppFunctionDeclaration(isDescribedByKDoc = true)
    suspend fun getNextTasks(): List<String> = VoiceStore.topTasks(this)
}
